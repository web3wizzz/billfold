import {
  planBringIn,
  planSendOut,
  quoteMove,
  realBringIn,
  realSendOut,
  type MoveInput,
  type MoveOutcome,
  type MoveQuote,
} from "./cross-chain";
import type { NetworkId } from "./networks";
import { planDeposit, planSpend, realDeposit, realSpend, type HoldOutcome } from "./unified-balance";

const env = (import.meta as { env?: { VITE_USE_MOCKS?: string } }).env;

/** Mocks stay on unless VITE_USE_MOCKS is the string "false". */
export const usingMocks = env?.VITE_USE_MOCKS !== "false";

export type { NetworkId, MoveQuote, MoveOutcome, HoldOutcome };
export { NETWORKS, networkById, seedRemote, totalUsdc, type RemoteBalances } from "./networks";
export { quoteMove } from "./cross-chain";
export { readUnified } from "./unified-balance";

export type CrossChainService = {
  quote(networkId: NetworkId): MoveQuote;
  bringIn(input: MoveInput): Promise<MoveOutcome>;
  sendOut(input: MoveInput): Promise<MoveOutcome>;
};

export type UnifiedBalanceService = {
  deposit(arc: number, amount: number): Promise<HoldOutcome>;
  spend(unified: number, amount: number, to: string): Promise<HoldOutcome>;
};

const mockCrossChain: CrossChainService = {
  quote: quoteMove,
  bringIn: async (input) => planBringIn(input),
  sendOut: async (input) => planSendOut(input),
};

const realCrossChain: CrossChainService = {
  quote: quoteMove,
  bringIn: async () => realBringIn(),
  sendOut: async () => realSendOut(),
};

const mockUnified: UnifiedBalanceService = {
  deposit: async (arc, amount) => planDeposit(arc, amount),
  spend: async (unified, amount, to) => planSpend(unified, amount, to),
};

const realUnified: UnifiedBalanceService = {
  deposit: async () => realDeposit(),
  spend: async () => realSpend(),
};

export function crossChain(): CrossChainService {
  return usingMocks ? mockCrossChain : realCrossChain;
}

export function unifiedBalance(): UnifiedBalanceService {
  return usingMocks ? mockUnified : realUnified;
}
