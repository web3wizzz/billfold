import { networkById, roundUsdc, type NetworkId } from "./networks";

export type MoveQuote = { fee: number; eta: string };

export type MoveOutcome =
  | { ok: true; fee: number; eta: string; debit: number; credit: number; label: string; inbound: boolean }
  | { ok: false; message: string };

export type MoveInput = {
  networkId: NetworkId;
  amount: number;
  available: number;
};

const refusal = "Your passkey has to approve this move. It cannot be signed for you.";

export function quoteMove(networkId: NetworkId): MoveQuote {
  const network = networkById(networkId);
  return { fee: network.fee, eta: network.eta };
}

export function planBringIn(input: MoveInput): MoveOutcome {
  const network = networkById(input.networkId);
  if (!Number.isFinite(input.amount) || input.amount <= network.fee) {
    return { ok: false, message: "Enter an amount larger than the fee." };
  }
  if (input.available < input.amount) {
    return { ok: false, message: `Not enough on ${network.name}.` };
  }
  return {
    ok: true,
    fee: network.fee,
    eta: network.eta,
    debit: roundUsdc(input.amount),
    credit: roundUsdc(input.amount - network.fee),
    label: `From ${network.name}`,
    inbound: true,
  };
}

export function planSendOut(input: MoveInput): MoveOutcome {
  const network = networkById(input.networkId);
  const cost = roundUsdc(input.amount + network.fee);
  if (!Number.isFinite(input.amount) || input.amount <= 0) {
    return { ok: false, message: "Enter an amount." };
  }
  if (input.available < cost) {
    return { ok: false, message: "Not enough on this wallet." };
  }
  return {
    ok: true,
    fee: network.fee,
    eta: network.eta,
    debit: cost,
    credit: roundUsdc(input.amount),
    label: `To ${network.name}`,
    inbound: false,
  };
}

/** Real path. A server route may call circleMoveRefusal(). Do not import that file here. */
export async function realBringIn(): Promise<MoveOutcome> {
  return { ok: false, message: refusal };
}

export async function realSendOut(): Promise<MoveOutcome> {
  return realBringIn();
}
