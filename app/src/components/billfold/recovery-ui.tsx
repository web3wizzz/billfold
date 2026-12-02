import { Check, ChevronRight, type LucideIcon } from "lucide-react";
import { useEffect, useState, type ReactNode } from "react";
import { Field } from "@/components/billfold/bits";
import { PrimaryButton } from "@/components/billfold/chrome";
import { formatWait, makePhrase, phraseMatches, quizSlots, type RecoveryContact, type RecoveryRequest, waitLeft } from "@/lib/billfold/recovery";
import { cn } from "@/lib/utils";

export function CheckRow({
  icon: Icon,
  title,
  body,
  done,
  onClick,
}: {
  icon: LucideIcon;
  title: string;
  body: string;
  done: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className="flex min-h-11 w-full items-center gap-3 rounded-card border border-line bg-surface p-4 text-left focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
    >
      <span className={cn("grid size-10 shrink-0 place-items-center rounded-full", done ? "bg-success-soft text-success" : "bg-primary-soft text-primary")}>
        {done ? <Check size={18} aria-hidden="true" /> : <Icon size={18} aria-hidden="true" />}
      </span>
      <span className="min-w-0 flex-1">
        <span className="block font-semibold">{title}</span>
        <span className="mt-0.5 block text-sm leading-5 text-muted">{body}</span>
      </span>
      <ChevronRight size={18} className="shrink-0 text-muted" aria-hidden="true" />
    </button>
  );
}

export function DeviceForm({ onSave }: { onSave: (label: string) => string | null }) {
  const [label, setLabel] = useState("");
  const [error, setError] = useState("");

  return (
    <form
      className="grid gap-4"
      onSubmit={(event) => {
        event.preventDefault();
        const message = onSave(label);
        setError(message ?? "");
      }}
    >
      <p className="text-sm leading-6 text-muted">
        Name the other phone or computer. You'll confirm with your face on that device. This one stays as it is.
      </p>
      <Field label="Device name" value={label} onChange={setLabel} placeholder="Ada's phone" />
      {error ? <p className="text-sm text-error">{error}</p> : null}
      <PrimaryButton type="submit">Add second device</PrimaryButton>
    </form>
  );
}

export function ContactsForm({
  initial,
  initialThreshold,
  onSave,
}: {
  initial: RecoveryContact[];
  initialThreshold: number;
  onSave: (contacts: RecoveryContact[], threshold: number) => string | null;
}) {
  const [people, setPeople] = useState<RecoveryContact[]>(
    initial.length > 0 ? initial : [{ id: rid(), name: "", reach: "" }],
  );
  const [threshold, setThreshold] = useState(initialThreshold);
  const [error, setError] = useState("");
  const filled = people.filter((person) => person.name.trim());
  const options = filled.length >= 3 ? [2, 3] : [2];

  return (
    <form
      className="grid gap-4"
      onSubmit={(event) => {
        event.preventDefault();
        const message = onSave(
          filled.map((person) => ({ ...person, name: person.name.trim(), reach: person.reach.trim() })),
          Math.min(threshold, filled.length),
        );
        setError(message ?? "");
      }}
    >
      <p className="text-sm leading-6 text-muted">
        Pick 2 or 3 people you trust. They don't get your money. They can only help you back in.
      </p>
      {people.map((person, index) => (
        <div key={person.id} className="grid gap-2 rounded-card border border-line bg-surface p-3">
          <Field
            label={`Person ${index + 1}`}
            value={person.name}
            onChange={(name) => setPeople((rows) => rows.map((row) => (row.id === person.id ? { ...row, name } : row)))}
            placeholder="Name"
          />
          <Field
            label="How to reach them"
            value={person.reach}
            onChange={(reach) => setPeople((rows) => rows.map((row) => (row.id === person.id ? { ...row, reach } : row)))}
            placeholder="Email or phone"
          />
          {people.length > 1 ? (
            <button
              type="button"
              className="min-h-11 text-left text-sm font-semibold text-muted"
              onClick={() => setPeople((rows) => rows.filter((row) => row.id !== person.id))}
            >
              Remove
            </button>
          ) : null}
        </div>
      ))}
      {people.length < 3 ? (
        <button
          type="button"
          className="min-h-11 font-semibold text-primary"
          onClick={() => setPeople((rows) => [...rows, { id: rid(), name: "", reach: "" }])}
        >
          Add another person
        </button>
      ) : null}
      <div>
        <p className="mb-2 text-sm font-medium text-muted" id="threshold-label">
          How many must agree
        </p>
        <div role="radiogroup" aria-labelledby="threshold-label" className="grid grid-cols-2 gap-2">
          {options.map((count) => (
            <button
              key={count}
              type="button"
              role="radio"
              aria-checked={threshold === count}
              onClick={() => setThreshold(count)}
              className={cn(
                "min-h-11 rounded-button border font-semibold focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary",
                threshold === count ? "border-primary bg-primary text-on-primary" : "border-line bg-surface",
              )}
            >
              {count} of {Math.max(filled.length, count)}
            </button>
          ))}
        </div>
      </div>
      {error ? <p className="text-sm text-error">{error}</p> : null}
      <PrimaryButton type="submit">Save recovery contacts</PrimaryButton>
    </form>
  );
}

export function PhraseSetup({ onConfirm }: { onConfirm: () => string | null }) {
  const [phrase] = useState<string[]>(() => makePhrase());
  const [slots] = useState(() => quizSlots());
  const [wrote, setWrote] = useState(false);
  const [answers, setAnswers] = useState(["", "", ""]);
  const [error, setError] = useState("");

  if (!wrote) {
    return (
      <div className="grid gap-4">
        <p className="text-sm leading-6 text-muted">
          Write these 12 words on paper, in order. This is the only time they appear. Billfold does not keep a copy.
        </p>
        <ol className="grid grid-cols-2 gap-2">
          {phrase.map((word, index) => (
            <li key={`${word}-${index}`} className="flex min-h-11 items-center gap-2 rounded-card bg-surface px-3">
              <span className="w-5 text-sm text-muted tabular">{index + 1}</span>
              <span className="font-medium">{word}</span>
            </li>
          ))}
        </ol>
        <button
          type="button"
          aria-pressed={false}
          onClick={() => setWrote(true)}
          className="min-h-11 rounded-button border border-line bg-surface font-semibold focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
        >
          I wrote them down
        </button>
      </div>
    );
  }

  return (
    <form
      className="grid gap-4"
      onSubmit={(event) => {
        event.preventDefault();
        if (!phraseMatches(phrase, slots, answers)) {
          setError("Those words don't match. Check the paper and try again.");
          return;
        }
        phrase.fill("");
        const message = onConfirm();
        setError(message ?? "");
      }}
    >
      <p className="text-sm leading-6 text-muted">Confirm 3 words from the paper. After this, the list is gone.</p>
      {slots.map((slot, index) => (
        <label key={slot} className="block">
          <span className="mb-1 block text-sm font-medium text-muted">Word {slot + 1}</span>
          <input
            value={answers[index]}
            autoComplete="off"
            autoCapitalize="none"
            spellCheck={false}
            onChange={(event) => {
              const next = [...answers];
              next[index] = event.target.value;
              setAnswers(next);
            }}
            className="min-h-12 w-full rounded-input border border-line bg-surface px-3 text-base outline-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          />
        </label>
      ))}
      {error ? <p className="text-sm text-error">{error}</p> : null}
      <PrimaryButton type="submit">Confirm recovery phrase</PrimaryButton>
    </form>
  );
}

export function WaitLine({ request }: { request: RecoveryRequest }) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), 30000);
    return () => window.clearInterval(id);
  }, []);
  const left = waitLeft(request, now);
  if (request.status !== "open") return null;
  if (left == null) {
    return <p className="text-sm leading-6 text-muted">The 48-hour wait starts when enough people agree.</p>;
  }
  if (left === 0) return <p className="text-sm font-semibold text-success">The wait is over.</p>;
  return (
    <p className="text-sm leading-6">
      <span className="font-semibold">{formatWait(left)}</span>
      <span className="text-muted"> left in the 48-hour wait.</span>
    </p>
  );
}

export function SectionLabel({ icon: Icon, title, children }: { icon: LucideIcon; title: string; children: ReactNode }) {
  return (
    <section className="mt-4 rounded-card border border-line bg-surface p-4">
      <div className="flex items-center gap-2">
        <Icon size={18} className="text-primary" aria-hidden="true" />
        <h2 className="font-semibold">{title}</h2>
      </div>
      <div className="mt-3">{children}</div>
    </section>
  );
}

function rid() {
  return `c_${Math.random().toString(36).slice(2, 8)}`;
}

export function AccountCode({ value }: { value: string }) {
  const [src, setSrc] = useState("");

  useEffect(() => {
    if (!value) return;
    let live = true;
    const ink = getComputedStyle(document.documentElement).getPropertyValue("--ink").trim();
    const paper = getComputedStyle(document.documentElement).getPropertyValue("--surface").trim();
    void import("qrcode").then((qr) =>
      qr.toDataURL(value, { margin: 1, width: 220, color: { dark: ink, light: paper } }).then((url) => {
        if (live) setSrc(url);
      }),
    );
    return () => {
      live = false;
    };
  }, [value]);

  if (!src) return <div className="mx-auto size-40 animate-pulse rounded-card bg-primary-soft" aria-hidden="true" />;
  return <img src={src} alt="" width={220} height={220} className="mx-auto rounded-card border border-line bg-surface p-2" />;
}

export async function readAddressCode(): Promise<string> {
  const Detector = (
    window as Window & {
      BarcodeDetector?: new (options: { formats: string[] }) => {
        detect: (source: CanvasImageSource) => Promise<Array<{ rawValue: string }>>;
      };
    }
  ).BarcodeDetector;
  if (!Detector || !navigator.mediaDevices?.getUserMedia) {
    throw new Error("Paste the address from the code. This browser cannot open the camera.");
  }
  const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } });
  const video = document.createElement("video");
  video.srcObject = stream;
  video.playsInline = true;
  await video.play();
  const detector = new Detector({ formats: ["qr_code"] });
  const started = Date.now();
  try {
    while (Date.now() - started < 8000) {
      const codes = await detector.detect(video);
      const hit = codes
        .map((code) => code.rawValue.trim())
        .find((value) => /^0x[a-fA-F0-9]{40}$/.test(value));
      if (hit) return hit;
      await new Promise((resolve) => window.setTimeout(resolve, 250));
    }
  } finally {
    stream.getTracks().forEach((track) => track.stop());
  }
  throw new Error("No code found. Paste the address instead.");
}
