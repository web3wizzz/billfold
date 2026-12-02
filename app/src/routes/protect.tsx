import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { KeyRound, ScrollText, Users } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { CheckRow, ContactsForm, DeviceForm, PhraseSetup } from "@/components/billfold/recovery-ui";
import { Screen } from "@/components/billfold/chrome";
import { methodFlags, readProtection, type RecoveryContact } from "@/lib/billfold/recovery";
import { useBillfold } from "@/lib/billfold/store";

export const Route = createFileRoute("/protect")({ component: ProtectPage });

type Step = "list" | "device" | "contacts" | "phrase";

function ProtectPage() {
  const protection = readProtection(useBillfold((s) => s.protection));
  const addDevice = useBillfold((s) => s.addDevice);
  const setRecoveryContacts = useBillfold((s) => s.setRecoveryContacts);
  const confirmPhrase = useBillfold((s) => s.confirmPhrase);
  const navigate = useNavigate();
  const [step, setStep] = useState<Step>("list");
  const flags = methodFlags(protection);

  const title =
    step === "device" ? "Second device" : step === "contacts" ? "Recovery contacts" : step === "phrase" ? "Recovery phrase" : "Protect your account";

  return (
    <Screen title={title} tabs={false} back={step === "list" ? "/wallet" : undefined}>
      {step !== "list" ? (
        <button type="button" onClick={() => setStep("list")} className="mb-4 min-h-11 text-sm font-semibold text-primary">
          Back to the checklist
        </button>
      ) : null}

      {step === "list" ? (
        <div className="grid gap-3">
          <p className="text-sm leading-6 text-muted">
            Two ways back in is enough. A recovery phrase is optional. Billfold never keeps those words.
          </p>
          <CheckRow
            icon={KeyRound}
            title="Add a second device"
            body={flags.device ? protection.devices.map((device) => device.label).join(", ") : "Another phone that can open this Billfold."}
            done={flags.device}
            onClick={() => setStep("device")}
          />
          <CheckRow
            icon={Users}
            title="Choose recovery contacts"
            body={
              flags.contacts
                ? `${protection.contacts.length} people, ${protection.threshold} must agree`
                : "2 or 3 people, and how many must agree."
            }
            done={flags.contacts}
            onClick={() => setStep("contacts")}
          />
          <CheckRow
            icon={ScrollText}
            title="Recovery phrase"
            body={flags.phrase ? "Written down. Not stored here." : "Optional. 12 words, shown once."}
            done={flags.phrase}
            onClick={() => (flags.phrase ? toast("The words were shown once and are not stored.") : setStep("phrase"))}
          />
          <button
            type="button"
            onClick={() => void navigate({ to: "/wallet" })}
            className="mt-2 min-h-11 font-semibold text-primary"
          >
            {flags.enough ? "Go to your wallet" : "I'll finish this later"}
          </button>
        </div>
      ) : null}

      {step === "device" ? (
        <DeviceForm
          onSave={(label) => {
            const result = addDevice(label);
            if (!result.ok) return result.message;
            toast(result.message);
            setStep("list");
            return null;
          }}
        />
      ) : null}

      {step === "contacts" ? (
        <ContactsForm
          initial={protection.contacts}
          initialThreshold={protection.threshold}
          onSave={(contacts: RecoveryContact[], threshold) => {
            const result = setRecoveryContacts(contacts, threshold);
            if (!result.ok) return result.message;
            toast(result.message);
            setStep("list");
            return null;
          }}
        />
      ) : null}

      {step === "phrase" ? (
        <PhraseSetup
          onConfirm={() => {
            const result = confirmPhrase();
            if (!result.ok) return result.message;
            toast(result.message);
            setStep("list");
            return null;
          }}
        />
      ) : null}
    </Screen>
  );
}
