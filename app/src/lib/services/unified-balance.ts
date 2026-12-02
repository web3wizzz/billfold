import { roundUsdc, totalUsdc, type RemoteBalances } from "./networks";

export type BalanceSnapshot = {
  arc: number;
  remote: RemoteBalances;
  unified: number;
  total: number;
};

export function readUnified(arc: number, remote: RemoteBalances, unified: number): BalanceSnapshot {
  return { arc, remote, unified, total: totalUsdc(arc, remote, unified) };
}

export type HoldOutcome =
  | { ok: true; amount: number; label: string; inbound: boolean }
  | { ok: false; message: string };

const refusal = "Your passkey has to approve this move. It cannot be signed for you.";

export function planDeposit(arc: number, amount: number): HoldOutcome {
  if (!Number.isFinite(amount) || amount <= 0) return { ok: false, message: "Enter an amount." };
  if (arc < amount) return { ok: false, message: "Not enough on this wallet." };
  return { ok: true, amount: roundUsdc(amount), label: "Held together", inbound: false };
}

export function planSpend(unified: number, amount: number, to: string): HoldOutcome {
  if (to.trim().length < 2) return { ok: false, message: "Enter who should receive it." };
  if (!Number.isFinite(amount) || amount <= 0) return { ok: false, message: "Enter an amount." };
  if (unified < amount) return { ok: false, message: "Not enough held together." };
  return { ok: true, amount: roundUsdc(amount), label: to.trim(), inbound: false };
}

/** Real path. A server route may call circleMoveRefusal(). Do not import that file here. */
export async function realDeposit(): Promise<HoldOutcome> {
  return { ok: false, message: refusal };
}

export async function realSpend(): Promise<HoldOutcome> {
  return realDeposit();
}
