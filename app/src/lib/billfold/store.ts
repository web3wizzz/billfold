import { create } from "zustand";
import { persist } from "zustand/middleware";
import { makeAddress, makeReceiptId } from "./format";
import {
  emptyProtection,
  readProtection,
  RECOVERY_WAIT_MS,
  type Protection,
  type RecoveryContact,
  type RecoveryRequest,
} from "./recovery";
import { crossChain, recoveryReady, seedRemote, unifiedBalance, type NetworkId, type RemoteBalances } from "./services";
import type { Account, Plan, Receipt, ReceiptKind, Subscription, ThemeMode } from "./types";

const DAY = 86_400_000;

const seedPlans: Plan[] = [
  {
    id: "1",
    merchantName: "Northline",
    name: "Northline Plus",
    amount: 15,
    intervalSec: 30 * 24 * 3600,
    intervalLabel: "month",
    paused: false,
  },
  {
    id: "2",
    merchantName: "Fieldnote",
    name: "Fieldnote Studio",
    amount: 8,
    intervalSec: 7 * 24 * 3600,
    intervalLabel: "week",
    paused: false,
  },
];

const emptyAccount = (): Account => ({
  onboarded: false,
  address: "",
  balance: 0,
  theme: "system",
  notifications: true,
  cardFrozen: false,
  passkeyLabel: "This device",
});

type State = {
  hasHydrated: boolean;
  account: Account;
  plans: Plan[];
  subscriptions: Subscription[];
  receipts: Receipt[];
  remote: RemoteBalances;
  unified: number;
  protection: Protection;
  setHydrated: (value: boolean) => void;
  setTheme: (theme: ThemeMode) => void;
  setNotifications: (on: boolean) => void;
  setCardFrozen: (frozen: boolean) => void;
  onboard: () => void;
  reset: () => void;
  addFunds: (amount: number) => Receipt;
  send: (to: string, amount: number) => { ok: boolean; receipt: Receipt };
  createPlan: (input: { name: string; amount: number; intervalLabel: string }) => Plan;
  subscribe: (planId: string) => { ok: boolean; message: string; subId?: string; receipt?: Receipt };
  cancel: (subId: string) => void;
  chargeDue: () => number;
  bringIn: (networkId: NetworkId, amount: number) => Promise<{ ok: boolean; message: string; receipt: Receipt }>;
  sendOut: (networkId: NetworkId, amount: number) => Promise<{ ok: boolean; message: string; receipt: Receipt }>;
  depositUnified: (amount: number) => Promise<{ ok: boolean; message: string; receipt: Receipt }>;
  spendUnified: (to: string, amount: number) => Promise<{ ok: boolean; message: string; receipt: Receipt }>;
  addDevice: (label: string) => { ok: boolean; message: string };
  setRecoveryContacts: (contacts: RecoveryContact[], threshold: number) => { ok: boolean; message: string };
  confirmPhrase: () => { ok: boolean; message: string };
  startRecovery: (input: { address: string; method: "phrase" | "contacts" }) => {
    ok: boolean;
    message: string;
    request?: RecoveryRequest;
  };
  agreeNext: (requestId: string) => { ok: boolean; message: string };
  cancelRecovery: (requestId: string) => { ok: boolean; message: string };
  finishRecovery: (requestId: string) => { ok: boolean; message: string };
};

function receipt(partial: Omit<Receipt, "id" | "currency" | "receiptId" | "fee" | "timestamp" | "status"> & Partial<Receipt>): Receipt {
  return {
    currency: "USDC",
    fee: 0,
    status: "success",
    timestamp: Date.now(),
    receiptId: makeReceiptId(),
    id: `r_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 6)}`,
    ...partial,
  };
}

function intervalMs(plan: Plan): number {
  return plan.intervalSec * 1000;
}

export const useBillfold = create<State>()(
  persist(
    (set, get) => ({
      hasHydrated: false,
      account: emptyAccount(),
      plans: seedPlans,
      subscriptions: [],
      receipts: [],
      remote: seedRemote(),
      unified: 0,
      protection: emptyProtection(),
      setHydrated: (value) => set({ hasHydrated: value }),
      setTheme: (theme) => set((s) => ({ account: { ...s.account, theme } })),
      setNotifications: (notifications) => set((s) => ({ account: { ...s.account, notifications } })),
      setCardFrozen: (cardFrozen) => set((s) => ({ account: { ...s.account, cardFrozen } })),
      onboard: () =>
        set((s) => ({
          account: {
            ...s.account,
            onboarded: true,
            address: s.account.address || makeAddress(),
            passkeyLabel: "This device",
          },
        })),
      reset: () =>
        set({
          account: emptyAccount(),
          plans: seedPlans,
          subscriptions: [],
          receipts: [],
          remote: seedRemote(),
          unified: 0,
          protection: emptyProtection(),
        }),
      addFunds: (amount) => {
        const row = receipt({
          type: "topup",
          merchantName: "Card top up",
          amount,
          status: "pending",
          note: "Sandbox card",
        });
        set((s) => ({
          account: { ...s.account, balance: round2(s.account.balance + amount) },
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return row;
      },
      send: (to, amount) => {
        const balance = get().account.balance;
        if (amount <= 0 || amount > balance) {
          const row = receipt({
            type: "payment",
            merchantName: to || "Payment",
            amount,
            status: "failed",
            note: amount > balance ? "Not enough balance" : "Enter an amount",
          });
          set((s) => ({ receipts: [row, ...s.receipts] }));
          return { ok: false, receipt: row };
        }
        const row = receipt({
          type: "payment",
          merchantName: to,
          amount,
          status: "pending",
        });
        set((s) => ({
          account: { ...s.account, balance: round2(s.account.balance - amount) },
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, receipt: row };
      },
      createPlan: (input) => {
        const interval =
          input.intervalLabel === "week"
            ? { intervalSec: 7 * 24 * 3600, intervalLabel: "week" }
            : input.intervalLabel === "year"
              ? { intervalSec: 365 * 24 * 3600, intervalLabel: "year" }
              : { intervalSec: 30 * 24 * 3600, intervalLabel: "month" };
        const plan: Plan = {
          id: String(Date.now()),
          merchantName: input.name.split(" ")[0] || "Merchant",
          name: input.name,
          amount: input.amount,
          paused: false,
          ...interval,
        };
        set((s) => ({ plans: [plan, ...s.plans] }));
        return plan;
      },
      subscribe: (planId) => {
        const state = get();
        const plan = state.plans.find((p) => p.id === planId);
        if (!plan) return { ok: false, message: "That plan is no longer available." };
        if (plan.paused) return { ok: false, message: "This plan is paused." };
        const existing = state.subscriptions.find((s) => s.planId === planId && s.status === "active");
        if (existing) return { ok: false, message: "You already have this plan." };

        const sub: Subscription = {
          id: `s_${Date.now().toString(36)}`,
          planId,
          status: "active",
          nextChargeAt: Date.now(),
          startedAt: Date.now(),
        };

        if (state.account.balance < plan.amount) {
          const row = receipt({
            type: "subscription",
            merchantName: plan.merchantName,
            amount: plan.amount,
            planId,
            status: "failed",
            note: "Not enough balance",
          });
          set((s) => ({
            subscriptions: [sub, ...s.subscriptions],
            receipts: [row, ...s.receipts],
          }));
          return {
            ok: true,
            subId: sub.id,
            receipt: row,
            message: "Subscribed. The first charge is waiting until your balance covers it.",
          };
        }

        const row = receipt({
          type: "subscription",
          merchantName: plan.merchantName,
          amount: plan.amount,
          planId,
          status: "pending",
          note: plan.name,
        });
        set((s) => ({
          subscriptions: [{ ...sub, nextChargeAt: Date.now() + intervalMs(plan) }, ...s.subscriptions],
          account: { ...s.account, balance: round2(s.account.balance - plan.amount) },
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, subId: sub.id, receipt: row, message: `${plan.merchantName} charged ${plan.amount.toFixed(2)} USDC.` };
      },
      cancel: (subId) =>
        set((s) => ({
          subscriptions: s.subscriptions.map((sub) =>
            sub.id === subId ? { ...sub, status: "cancelled" } : sub,
          ),
        })),
      chargeDue: () => {
        const now = Date.now();
        let charged = 0;
        const state = get();
        let balance = state.account.balance;
        const receipts = [...state.receipts];
        const pendingIds: string[] = [];
        const subscriptions = state.subscriptions.map((sub) => {
          if (sub.status !== "active" || sub.nextChargeAt > now) return sub;
          const plan = state.plans.find((p) => p.id === sub.planId);
          if (!plan || plan.paused) return sub;
          if (balance < plan.amount) return sub;
          balance = round2(balance - plan.amount);
          charged += 1;
          const row = receipt({
            type: "subscription" satisfies ReceiptKind,
            merchantName: plan.merchantName,
            amount: plan.amount,
            planId: plan.id,
            status: "pending",
            note: plan.name,
          });
          pendingIds.push(row.id);
          receipts.unshift(row);
          return { ...sub, nextChargeAt: now + intervalMs(plan) };
        });
        set({
          account: { ...state.account, balance },
          receipts,
          subscriptions,
        });
        for (const id of pendingIds) queueSuccess(set, id);
        return charged;
      },
      bringIn: async (networkId, amount) => {
        const state = get();
        const outcome = await crossChain().bringIn({
          networkId,
          amount,
          available: state.remote?.[networkId] ?? 0,
        });
        if (!outcome.ok) {
          const row = receipt({
            type: "received",
            merchantName: "From another network",
            amount,
            status: "failed",
            note: outcome.message,
          });
          set((s) => ({ receipts: [row, ...s.receipts] }));
          return { ok: false, message: outcome.message, receipt: row };
        }
        const row = receipt({
          type: "received",
          merchantName: outcome.label,
          amount: outcome.credit,
          fee: outcome.fee,
          status: "pending",
          note: outcome.eta,
        });
        set((s) => ({
          remote: { ...(s.remote ?? seedRemote()), [networkId]: round2((s.remote?.[networkId] ?? 0) - outcome.debit) },
          account: { ...s.account, balance: round2(s.account.balance + outcome.credit) },
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, message: `${outcome.label} added ${outcome.credit.toFixed(2)} USDC.`, receipt: row };
      },
      sendOut: async (networkId, amount) => {
        const state = get();
        const outcome = await crossChain().sendOut({
          networkId,
          amount,
          available: state.account.balance,
        });
        if (!outcome.ok) {
          const row = receipt({
            type: "payment",
            merchantName: "To another network",
            amount,
            status: "failed",
            note: outcome.message,
          });
          set((s) => ({ receipts: [row, ...s.receipts] }));
          return { ok: false, message: outcome.message, receipt: row };
        }
        const row = receipt({
          type: "payment",
          merchantName: outcome.label,
          amount,
          fee: outcome.fee,
          status: "pending",
          note: outcome.eta,
        });
        set((s) => ({
          account: { ...s.account, balance: round2(s.account.balance - outcome.debit) },
          remote: { ...(s.remote ?? seedRemote()), [networkId]: round2((s.remote?.[networkId] ?? 0) + outcome.credit) },
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, message: `Sent ${amount.toFixed(2)} USDC. ${outcome.eta}.`, receipt: row };
      },
      depositUnified: async (amount) => {
        const outcome = await unifiedBalance().deposit(get().account.balance, amount);
        if (!outcome.ok) {
          const row = receipt({
            type: "payment",
            merchantName: "Held together",
            amount,
            status: "failed",
            note: outcome.message,
          });
          set((s) => ({ receipts: [row, ...s.receipts] }));
          return { ok: false, message: outcome.message, receipt: row };
        }
        const row = receipt({
          type: "payment",
          merchantName: outcome.label,
          amount: outcome.amount,
          status: "pending",
          note: "Ready to spend from any network",
        });
        set((s) => ({
          account: { ...s.account, balance: round2(s.account.balance - outcome.amount) },
          unified: round2(s.unified + outcome.amount),
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, message: "That amount is now held together.", receipt: row };
      },
      spendUnified: async (to, amount) => {
        const outcome = await unifiedBalance().spend(get().unified, amount, to);
        if (!outcome.ok) {
          const row = receipt({
            type: "payment",
            merchantName: to || "Payment",
            amount,
            status: "failed",
            note: outcome.message,
          });
          set((s) => ({ receipts: [row, ...s.receipts] }));
          return { ok: false, message: outcome.message, receipt: row };
        }
        const row = receipt({
          type: "payment",
          merchantName: outcome.label,
          amount: outcome.amount,
          status: "pending",
          note: "Sent from money held together",
        });
        set((s) => ({
          unified: round2(s.unified - outcome.amount),
          receipts: [row, ...s.receipts],
        }));
        queueSuccess(set, row.id);
        return { ok: true, message: `Sent ${outcome.amount.toFixed(2)} USDC.`, receipt: row };
      },
      addDevice: (label) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const name = label.trim();
        if (name.length < 2) return { ok: false, message: "Name the device." };
        set((s) => ({
          protection: {
            ...readProtection(s.protection),
            devices: [
              ...readProtection(s.protection).devices,
              { id: `d_${Date.now().toString(36)}`, label: name, addedAt: Date.now() },
            ],
          },
        }));
        return { ok: true, message: `${name} can open this Billfold.` };
      },
      setRecoveryContacts: (contacts, threshold) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const people = contacts
          .map((person) => ({ ...person, name: person.name.trim(), reach: person.reach.trim() }))
          .filter((person) => person.name);
        if (people.length < 2 || people.length > 3) {
          return { ok: false, message: "Choose 2 or 3 people." };
        }
        if (threshold < 2 || threshold > people.length) {
          return { ok: false, message: "Choose how many must agree." };
        }
        set((s) => ({
          protection: { ...readProtection(s.protection), contacts: people, threshold },
        }));
        return { ok: true, message: "Recovery contacts saved." };
      },
      confirmPhrase: () => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        set((s) => ({ protection: { ...readProtection(s.protection), phraseSet: true } }));
        return { ok: true, message: "Recovery phrase is set. Billfold does not keep a copy." };
      },
      startRecovery: ({ address, method }) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const accountAddress = address.trim();
        if (!/^0x[a-fA-F0-9]{40}$/.test(accountAddress)) {
          return { ok: false, message: "Enter the full account address." };
        }
        const protection = readProtection(get().protection);
        const existing = protection.requests.find(
          (request) => request.status === "open" && request.accountAddress.toLowerCase() === accountAddress.toLowerCase(),
        );
        if (existing) return { ok: true, message: "This request is already open.", request: existing };
        const now = Date.now();
        const known =
          get().account.address.toLowerCase() === accountAddress.toLowerCase() ? protection.contacts : [];
        const threshold = method === "phrase" ? 1 : known.length >= 2 ? protection.threshold : 2;
        const approvals =
          method === "phrase"
            ? [{ name: "Recovery phrase", at: now }]
            : known[0]
              ? [{ name: known[0].name, at: now }]
              : [];
        const request: RecoveryRequest = {
          id: `rv_${now.toString(36)}`,
          accountAddress,
          method,
          startedAt: now,
          threshold,
          approvals,
          executableAt: approvals.length >= threshold ? now + RECOVERY_WAIT_MS : null,
          status: "open",
        };
        set((s) => ({
          protection: { ...readProtection(s.protection), requests: [request, ...readProtection(s.protection).requests] },
        }));
        return { ok: true, message: "Request started.", request };
      },
      agreeNext: (requestId) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const protection = readProtection(get().protection);
        const request = protection.requests.find((row) => row.id === requestId && row.status === "open");
        if (!request) return { ok: false, message: "That request is closed." };
        if (request.approvals.length >= request.threshold) return { ok: false, message: "Enough people have already agreed." };
        const known =
          get().account.address.toLowerCase() === request.accountAddress.toLowerCase() ? protection.contacts : [];
        const next = known.find((person) => !request.approvals.some((approval) => approval.name === person.name));
        const name = next?.name ?? `Person ${request.approvals.length + 1}`;
        const approvals = [...request.approvals, { name, at: Date.now() }];
        const executableAt =
          approvals.length >= request.threshold ? request.executableAt ?? Date.now() + RECOVERY_WAIT_MS : request.executableAt;
        set((s) => ({
          protection: {
            ...readProtection(s.protection),
            requests: readProtection(s.protection).requests.map((row) =>
              row.id === requestId ? { ...row, approvals, executableAt } : row,
            ),
          },
        }));
        return { ok: true, message: `${name} agreed.` };
      },
      cancelRecovery: (requestId) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const request = readProtection(get().protection).requests.find((row) => row.id === requestId);
        if (!request || request.status !== "open") return { ok: false, message: "That request is already closed." };
        if (get().account.address.toLowerCase() !== request.accountAddress.toLowerCase()) {
          return { ok: false, message: "Cancel this from a device that already has the Billfold." };
        }
        set((s) => ({
          protection: {
            ...readProtection(s.protection),
            requests: readProtection(s.protection).requests.map((row) =>
              row.id === requestId ? { ...row, status: "cancelled" } : row,
            ),
          },
        }));
        return { ok: true, message: "Recovery cancelled." };
      },
      finishRecovery: (requestId) => {
        const gate = recoveryReady();
        if (!gate.ok) return gate;
        const request = readProtection(get().protection).requests.find((row) => row.id === requestId);
        if (!request || request.status !== "open") return { ok: false, message: "That request is closed." };
        if (!request.executableAt || Date.now() < request.executableAt) {
          return { ok: false, message: "The wait is not over yet." };
        }
        set((s) => ({
          account: {
            ...s.account,
            onboarded: true,
            address: request.accountAddress,
            passkeyLabel: "This device",
          },
          protection: {
            ...readProtection(s.protection),
            requests: readProtection(s.protection).requests.map((row) =>
              row.id === requestId ? { ...row, status: "done" } : row,
            ),
          },
        }));
        return { ok: true, message: "This device can open the Billfold." };
      },
    }),
    {
      name: "billfold",
      partialize: (s) => ({
        account: s.account,
        plans: s.plans,
        subscriptions: s.subscriptions,
        receipts: s.receipts,
        remote: s.remote,
        unified: s.unified,
        protection: s.protection,
      }),
      onRehydrateStorage: () => (state) => {
        state?.setHydrated(true);
        const pending = state?.receipts.filter((row) => row.status === "pending") ?? [];
        if (pending.length === 0) return;
        window.setTimeout(() => {
          const ids = new Set(pending.map((row) => row.id));
          useBillfold.setState((s) => ({
            receipts: s.receipts.map((row) => (ids.has(row.id) && row.status === "pending" ? { ...row, status: "success" } : row)),
          }));
        }, 900);
      },
    },
  ),
);

function queueSuccess(set: (partial: (state: State) => Partial<State>) => void, id: string) {
  if (!id || typeof window === "undefined") return;
  window.setTimeout(() => {
    set((s) => ({
      receipts: s.receipts.map((row) => (row.id === id && row.status === "pending" ? { ...row, status: "success" } : row)),
    }));
  }, 900);
}

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

export function upcomingWithin3Days(subs: Subscription[], plans: Plan[], now = Date.now()) {
  return subs
    .filter((s) => s.status === "active")
    .map((s) => ({ sub: s, plan: plans.find((p) => p.id === s.planId) }))
    .filter((row): row is { sub: Subscription; plan: Plan } => Boolean(row.plan))
    .filter((row) => row.sub.nextChargeAt - now <= 3 * DAY && row.sub.nextChargeAt >= now - DAY);
}

if (typeof window !== "undefined" && useBillfold.persist.hasHydrated()) {
  useBillfold.getState().setHydrated(true);
}
