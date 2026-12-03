const mocks = import.meta.env.VITE_USE_MOCKS !== "false";

export const recoveryNotLive =
  "Recovery on the network is not connected yet. This demo keeps protection on this device until that update is merged.";

export type RecoveryResult = { ok: true } | { ok: false; message: string };

/** Real calls wait for the account update in feat/recovery. Until then only the mock path runs. */
export function recoveryReady(): RecoveryResult {
  if (mocks) return { ok: true };
  return { ok: false, message: recoveryNotLive };
}
