import { createFileRoute, Link } from "@tanstack/react-router";
import { useState } from "react";
import { BalanceCard, EmptyState, TxRow } from "@/components/billfold/bits";
import { Screen } from "@/components/billfold/chrome";
import { BreakdownSheet, MoveSheet, NetworkRows } from "@/components/billfold/move-sheets";
import { ReceiptSheet } from "@/components/billfold/sheets";
import { formatUsdc } from "@/lib/billfold/format";
import { methodFlags, openRequestFor, readProtection, requestPhase } from "@/lib/billfold/recovery";
import { totalUsdc } from "@/lib/billfold/services";
import { upcomingWithin3Days, useBillfold } from "@/lib/billfold/store";
import type { Receipt } from "@/lib/billfold/types";

export const Route = createFileRoute("/wallet")({ component: WalletHome });

function WalletHome() {
  const account = useBillfold((s) => s.account);
  const receipts = useBillfold((s) => s.receipts);
  const subs = useBillfold((s) => s.subscriptions);
  const plans = useBillfold((s) => s.plans);
  const remote = useBillfold((s) => s.remote);
  const unified = useBillfold((s) => s.unified);
  const protection = readProtection(useBillfold((s) => s.protection));
  const [open, setOpen] = useState<Receipt | null>(null);
  const [panel, setPanel] = useState<"breakdown" | "in" | "out" | null>(null);
  const recent = receipts.slice(0, 4);
  const upcoming = upcomingWithin3Days(subs, plans);
  const short = upcoming.filter((row) => account.balance < row.plan.amount);
  const total = totalUsdc(account.balance, remote ?? { "base-sepolia": 0, "ethereum-sepolia": 0, "polygon-amoy": 0 }, unified ?? 0);
  const flags = methodFlags(protection);
  const recoveryRequest = openRequestFor(protection, account.address);

  return (
    <Screen>
      <BalanceCard balance={total} label="Total balance" />
      <NetworkRows onOpen={setPanel} />

      {recoveryRequest ? (
        <section className="mt-4 rounded-card border border-warning/30 bg-warning-soft p-4">
          <p className="font-semibold">A new device wants to open this Billfold</p>
          <p className="mt-1 text-sm leading-6 text-muted">
            {recoveryRequest.approvals.length} of {recoveryRequest.threshold} agreed.
            {requestPhase(recoveryRequest) === "ready" ? " The wait is over." : " You can cancel this from Security."}
          </p>
          <Link to="/security" className="mt-3 inline-flex min-h-11 items-center font-semibold text-accent-deep">
            Review request
          </Link>
        </section>
      ) : null}

      {flags.none && total > 50 ? (
        <section className="mt-4 rounded-card border border-error/40 bg-error-soft p-4">
          <p className="font-semibold">This balance has no way back in</p>
          <p className="mt-1 text-sm leading-6 text-muted">
            Add a second device or recovery contacts before you lose this phone. A recovery phrase is optional.
          </p>
          <Link to="/protect" className="mt-3 inline-flex min-h-11 items-center font-semibold text-error">
            Finish protecting your account
          </Link>
        </section>
      ) : !flags.enough ? (
        <section className="mt-4 rounded-card border border-line bg-primary-soft p-4">
          <p className="font-semibold">Finish protecting your account</p>
          <p className="mt-1 text-sm leading-6 text-muted">
            {flags.count} of 2 ways back in are set. Add another before you rely on one device.
          </p>
          <Link to="/protect" className="mt-3 inline-flex min-h-11 items-center font-semibold text-primary">
            Continue
          </Link>
        </section>
      ) : null}

      {short.length > 0 ? (
        <section className="mt-4 rounded-card border border-warning/30 bg-warning-soft p-4">
          <p className="font-semibold">Balance may be short</p>
          <p className="mt-1 text-sm leading-6 text-muted">
            {short[0].plan.merchantName} charges {formatUsdc(short[0].plan.amount)} USDC soon. Add funds so it goes through.
          </p>
          <Link to="/add-funds" className="mt-3 inline-flex min-h-11 items-center font-semibold text-accent-deep">
            Add funds
          </Link>
        </section>
      ) : null}

      {upcoming.length > 0 ? (
        <section className="mt-6">
          <h2 className="font-display text-xl font-bold">Upcoming</h2>
          <ul className="mt-2 grid gap-2">
            {upcoming.map(({ sub, plan }) => (
              <li key={sub.id} className="flex items-center justify-between rounded-card bg-surface px-4 py-3 soft-shadow">
                <span>
                  <span className="block font-medium">{plan.merchantName}</span>
                  <span className="text-sm text-muted">
                    {sub.nextChargeAt <= Date.now() ? "Waiting for funds" : plan.name}
                  </span>
                </span>
                <span className="font-semibold tabular">{formatUsdc(plan.amount)}</span>
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      <section className="mt-6">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-xl font-bold">Recent</h2>
          {recent.length > 0 ? (
            <Link to="/activity" className="min-h-11 text-sm font-semibold text-primary">
              See all
            </Link>
          ) : null}
        </div>
        {recent.length === 0 ? (
          <div className="mt-3">
            <EmptyState
              title="Nothing here yet"
              body="Add funds, then approve a plan. Every payment lands here as a receipt."
              action={
                <Link to="/add-funds" className="inline-flex min-h-11 items-center justify-center rounded-button bg-primary px-4 font-semibold text-on-primary">
                  Add funds
                </Link>
              }
            />
            <Link to="/checkout/$planId" params={{ planId: "1" }} className="mt-3 block text-center text-sm font-semibold text-primary">
              Preview a sample plan
            </Link>
          </div>
        ) : (
          <ul className="mt-1">
            {recent.map((row) => (
              <li key={row.id}>
                <TxRow receipt={row} onOpen={setOpen} />
              </li>
            ))}
          </ul>
        )}
      </section>
      <ReceiptSheet receipt={open} onClose={() => setOpen(null)} />
      <BreakdownSheet open={panel === "breakdown"} onClose={() => setPanel(null)} />
      <MoveSheet mode="in" open={panel === "in"} onClose={() => setPanel(null)} />
      <MoveSheet mode="out" open={panel === "out"} onClose={() => setPanel(null)} />
    </Screen>
  );
}
