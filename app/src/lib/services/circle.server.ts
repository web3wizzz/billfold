/**
 * Server-only. Import this from a server route, never from a client component.
 * Reads CIRCLE_API_KEY and never returns the value.
 */
export function circleMoveRefusal(): { ok: false; message: string } {
  void process.env.CIRCLE_API_KEY;
  return {
    ok: false,
    message: "Your passkey has to approve this move. It cannot be signed for you.",
  };
}
