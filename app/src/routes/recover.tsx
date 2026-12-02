import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { QrCode, ScrollText, Users } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { WaitLine, readAddressCode } from "@/components/billfold/recovery-ui";
import { PrimaryButton, Screen } from "@/components/billfold/chrome";
import { usingMocks } from "@/lib/billfold/services";
import { readProtection, requestPhase, type RecoveryRequest } from "@/lib/billfold/recovery";
import { useBillfold } from "@/lib/billfold/store";

export const Route = createFileRoute("/recover")({ component: RecoverPage });

type Step = "find" | "choose" | "phrase" | "status";

function RecoverPage() {
  const account = useBillfold((s) => s.account);
  const protection = readProtection(useBillfold((s) => s.protection));
  const startRecovery = useBillfold((s) => s.startRecovery);
  const agreeNext = useBillfold((s) => s.agreeNext);
  const finishRecovery = useBillfold((s) => s.finishRecovery);
  const navigate = useNavigate();
  const [step, setStep] = useState<Step>("find");
  const [address, setAddress] = useState("");
  const [words, setWords] = useState<string[]>(Array.from({ length: 12 }, () => ""));
  const [error, setError] = useState("");
  const [requestId, setRequestId] = useState<string | null>(null);

  const request = protection.requests.find((row) => row.id === requestId);

  function begin(method: "phrase" | "contacts", next: Step) {
    const result = startRecovery({ address, method });
    if (!result.ok || !result.request) {
      setError(result.message);
      return;
    }
    setRequestId(result.request.id);
    setError("");
    setStep(next);
  }

  return (
    <Screen title="Recover account" tabs={false} guard={false} back="/">
      {step === "find" ? (
        <form
          className="grid gap-4"
          onSubmit={(event) => {
            event.preventDefault();
            if (!/^0x[a-fA-F0-9]{40}$/.test(address.trim())) {
              setError("Enter the full account address.");
              return;
            }
            setError("");
            setStep("choose");
          }}
        >
          <p className="text-sm leading-6 text-muted">
            Find the Billfold with its address, or scan the code from a device that already has it.
          </p>
          <label className="block">
            <span className="mb-1 flex items-center gap-2 text-sm font-medium text-muted">
              <QrCode size={16} aria-hidden="true" />
              Account address
            </span>
            <textarea
              value={address}
              rows={3}
              spellCheck={false}
              autoCapitalize="none"
              onChange={(event) => setAddress(event.target.value.trim())}
              placeholder="0x…"
              className="min-h-24 w-full rounded-input border border-line bg-surface px-3 py-3 font-mono text-sm outline-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
            />
          </label>
          {account.address ? (
            <button
              type="button"
              className="min-h-11 text-left text-sm font-semibold text-primary"
              onClick={() => setAddress(account.address)}
            >
              Use the address on this device
            </button>
          ) : null}
          <button
            type="button"
            className="inline-flex min-h-11 items-center gap-2 text-left text-sm font-semibold text-primary"
            onClick={() => {
              void readAddressCode().then(
                (found) => {
                  setAddress(found);
                  setError("");
                },
                (reason: unknown) => setError(reason instanceof Error ? reason.message : "Could not read that code."),
              );
            }}
          >
            <QrCode size={16} aria-hidden="true" />
            Scan a code
          </button>
          {error ? <p className="text-sm text-error">{error}</p> : null}
          <PrimaryButton type="submit">Find account</PrimaryButton>
        </form>
      ) : null}

      {step === "choose" ? (
        <div className="grid gap-3">
          <p className="text-sm leading-6 text-muted">How should we open this Billfold on a new device?</p>
          <button
            type="button"
            onClick={() => setStep("phrase")}
            className="flex min-h-11 items-center gap-3 rounded-card border border-line bg-surface p-4 text-left focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          >
            <ScrollText className="text-primary" size={18} aria-hidden="true" />
            <span>
              <span className="block font-semibold">Use a recovery phrase</span>
              <span className="text-sm text-muted">Enter the 12 words you wrote down.</span>
            </span>
          </button>
          <button
            type="button"
            onClick={() => begin("contacts", "status")}
            className="flex min-h-11 items-center gap-3 rounded-card border border-line bg-surface p-4 text-left focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          >
            <Users className="text-primary" size={18} aria-hidden="true" />
            <span>
              <span className="block font-semibold">Ask recovery contacts</span>
              <span className="text-sm text-muted">They agree, then a 48-hour wait starts.</span>
            </span>
          </button>
          {error ? <p className="text-sm text-error">{error}</p> : null}
        </div>
      ) : null}

      {step === "phrase" ? (
        <form
          className="grid gap-3"
          onSubmit={(event) => {
            event.preventDefault();
            if (words.some((word) => word.trim().length < 2)) {
              setError("Enter all 12 words.");
              return;
            }
            setWords(Array.from({ length: 12 }, () => ""));
            begin("phrase", "status");
          }}
        >
          <p className="text-sm leading-6 text-muted">Type the 12 words in order. They are not saved on this device.</p>
          <div className="grid grid-cols-2 gap-2">
            {words.map((word, index) => (
              <label key={index} className="block">
                <span className="sr-only">Word {index + 1}</span>
                <input
                  value={word}
                  autoCapitalize="none"
                  autoComplete="off"
                  spellCheck={false}
                  placeholder={`${index + 1}`}
                  onChange={(event) => {
                    const next = [...words];
                    next[index] = event.target.value;
                    setWords(next);
                  }}
                  className="min-h-11 w-full rounded-input border border-line bg-surface px-3 text-base outline-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
                />
              </label>
            ))}
          </div>
          {error ? <p className="text-sm text-error">{error}</p> : null}
          <PrimaryButton type="submit">Submit recovery phrase</PrimaryButton>
        </form>
      ) : null}

      {step === "status" && request ? <Status request={request} mocks={usingMocks} onAgree={() => {
        const result = agreeNext(request.id);
        toast(result.message);
      }} onFinish={() => {
        const result = finishRecovery(request.id);
        if (!result.ok) {
          toast(result.message);
          return;
        }
        toast(result.message);
        void navigate({ to: "/wallet" });
      }} /> : null}

      {step !== "find" ? (
        <Link to="/" className="mt-6 inline-flex min-h-11 items-center text-sm font-semibold text-muted">
          Back to welcome
        </Link>
      ) : null}
    </Screen>
  );
}

function Status({
  request,
  mocks,
  onAgree,
  onFinish,
}: {
  request: RecoveryRequest;
  mocks: boolean;
  onAgree: () => void;
  onFinish: () => void;
}) {
  const phase = requestPhase(request);
  return (
    <div className="grid gap-3">
      <h2 className="font-display text-xl font-bold">Waiting to open this Billfold</h2>
      <p className="text-sm leading-6 text-muted">
        {request.approvals.length} of {request.threshold} agreed. Cancel is available on a device that already has this Billfold.
      </p>
      <ul className="rounded-card border border-line bg-surface p-4 text-sm">
        {request.approvals.length === 0 ? <li className="text-muted">No one has agreed yet.</li> : null}
        {request.approvals.map((approval) => (
          <li key={`${approval.name}-${approval.at}`} className="min-h-11 py-2">
            {approval.name} agreed
          </li>
        ))}
      </ul>
      <WaitLine request={request} />
      {mocks && request.method === "contacts" && request.approvals.length < request.threshold ? (
        <button type="button" onClick={onAgree} className="min-h-11 text-left text-sm font-semibold text-primary">
          Demo: the next person agreed
        </button>
      ) : null}
      <PrimaryButton disabled={phase !== "ready"} onClick={onFinish}>
        {phase === "ready" ? "Open on this device" : "Still waiting"}
      </PrimaryButton>
    </div>
  );
}
