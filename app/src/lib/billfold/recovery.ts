export const RECOVERY_WAIT_MS = 48 * 60 * 60 * 1000;

const WORDS = [
  "amber", "anchor", "apple", "apricot", "arch", "autumn", "badge", "baker",
  "bamboo", "beach", "birch", "bloom", "butter", "brook", "cabin", "candle",
  "canvas", "cedar", "chalk", "cinder", "cloud", "cobalt", "coral", "cradle",
  "creek", "daisy", "dune", "ember", "fable", "feather", "flint", "frost",
  "garden", "ginger", "glade", "harbor", "hazel", "honey", "iris", "ivory",
  "jasper", "juniper", "kettle", "lagoon", "lantern", "lemon", "lilac", "linen",
  "maple", "marble", "meadow", "mist", "nectar", "olive", "orchid", "paper",
  "pebble", "pepper", "plum", "quartz", "quilt", "river", "robin", "saffron",
  "sage", "silk", "silver", "sparrow", "stone", "sunrise", "thistle", "timber",
  "tulip", "velvet", "violet", "willow", "window", "winter", "wool", "yellow",
];

export type PasskeyDevice = {
  id: string;
  label: string;
  addedAt: number;
};

export type RecoveryContact = {
  id: string;
  name: string;
  reach: string;
};

export type RecoveryApproval = {
  name: string;
  at: number;
};

export type RecoveryRequest = {
  id: string;
  accountAddress: string;
  method: "phrase" | "contacts";
  startedAt: number;
  executableAt: number | null;
  threshold: number;
  approvals: RecoveryApproval[];
  status: "open" | "cancelled" | "done";
};

export type Protection = {
  devices: PasskeyDevice[];
  contacts: RecoveryContact[];
  threshold: number;
  phraseSet: boolean;
  requests: RecoveryRequest[];
};

export function emptyProtection(): Protection {
  return { devices: [], contacts: [], threshold: 2, phraseSet: false, requests: [] };
}

export function readProtection(value: Protection | undefined): Protection {
  if (!value) return emptyProtection();
  return {
    devices: value.devices ?? [],
    contacts: value.contacts ?? [],
    threshold: value.threshold || 2,
    phraseSet: Boolean(value.phraseSet),
    requests: value.requests ?? [],
  };
}

export function methodFlags(protection: Protection) {
  const device = protection.devices.length > 0;
  const contacts =
    protection.contacts.length >= 2 &&
    protection.contacts.length <= 3 &&
    protection.threshold >= 2 &&
    protection.threshold <= protection.contacts.length;
  const phrase = protection.phraseSet;
  const count = Number(device) + Number(contacts) + Number(phrase);
  return { device, contacts, phrase, count, enough: count >= 2, none: count === 0 };
}

export function makePhrase(): string[] {
  const picked: string[] = [];
  const used = new Set<number>();
  while (picked.length < 12) {
    const index = Math.floor(Math.random() * WORDS.length);
    if (used.has(index)) continue;
    used.add(index);
    picked.push(WORDS[index]);
  }
  return picked;
}

export function quizSlots(): number[] {
  const slots = new Set<number>();
  while (slots.size < 3) slots.add(Math.floor(Math.random() * 12));
  return [...slots].sort((a, b) => a - b);
}

export function phraseMatches(phrase: string[], slots: number[], answers: string[]): boolean {
  return slots.every((slot, index) => answers[index]?.trim().toLowerCase() === phrase[slot]);
}

export function requestPhase(request: RecoveryRequest, now = Date.now()): RecoveryRequest["status"] | "waiting" | "ready" {
  if (request.status !== "open") return request.status;
  if (request.executableAt == null) return "waiting";
  return now >= request.executableAt ? "ready" : "waiting";
}

export function waitLeft(request: RecoveryRequest, now = Date.now()): number | null {
  if (request.executableAt == null || request.status !== "open") return null;
  return Math.max(0, request.executableAt - now);
}

export function formatWait(ms: number): string {
  const totalMinutes = Math.max(1, Math.ceil(ms / 60000));
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  if (hours <= 0) return `${minutes} minute${minutes === 1 ? "" : "s"}`;
  if (minutes === 0) return `${hours} hour${hours === 1 ? "" : "s"}`;
  return `${hours} hour${hours === 1 ? "" : "s"} ${minutes} minute${minutes === 1 ? "" : "s"}`;
}

export function openRequestFor(protection: Protection, address: string): RecoveryRequest | undefined {
  return protection.requests.find(
    (request) => request.accountAddress.toLowerCase() === address.toLowerCase() && request.status === "open",
  );
}
