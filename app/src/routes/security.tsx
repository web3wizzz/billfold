import { createFileRoute, Link } from "@tanstack/react-router";
import { Bell, KeyRound, ScrollText, Users } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { AccountCode, ContactsForm, DeviceForm, PhraseSetup, SectionLabel, WaitLine } from "@/components/billfold/recovery-ui";
import { Screen } from "@/components/billfold/chrome";
import { methodFlags, readProtection, requestPhase, type RecoveryContact } from "@/lib/billfold/recovery";
import { useBillfold } from "@/lib/billfold/store";

export const Route = createFileRoute("/security")({ component: SecurityPage });

type Panel = "none" | "device" | "contacts" | "phrase";

function SecurityPage() {
  const account = useBillfold((s) => s.account);
  const protection = readProtection(useBillfold((s) => s.protection));
  const addDevice = useBillfold((s) => s.addDevice);
  const setRecoveryContacts = useBillfold((s) => s.setRecoveryContacts);
  const confirmPhrase = useBillfold((s) => s.confirmPhrase);
  const cancelRecovery = useBillfold((s) => s.cancelRecovery);
  const [panel, setPanel] = useState<Panel>("none");
  const flags = methodFlags(protection);
  const open = protection.requests.filter(
    (request) => request.status === "open" && request.accountAddress.toLowerCase() === account.address.toLowerCase(),
  );

  return (
    <Screen title="Security center" back="/settings">
      <p className="text-sm leading-6 text-muted">
        {flags.enough
          ? `${flags.count} ways back in are set.`
          : "Finish at least two: a second device, recovery contacts, or a recovery phrase."}
      </p>

      {panel === "device" ? (
        <div className="mt-4">
          <DeviceForm
            onSave={(label) => {
              const result = addDevice(label);
              if (!result.ok) return result.message;
              toast(result.message);
              setPanel("none");
              return null;
            }}
          />
        </div>
      ) : null}
      {panel === "contacts" ? (
        <div className="mt-4">
          <ContactsForm
            initial={protection.contacts}
            initialThreshold={protection.threshold}
            onSave={(contacts: RecoveryContact[], threshold) => {
              const result = setRecoveryContacts(contacts, threshold);
              if (!result.ok) return result.message;
              toast(result.message);
              setPanel("none");
              return null;
            }}
          />
        </div>
      ) : null}
      {panel === "phrase" ? (
        <div className="mt-4">
          <PhraseSetup
            onConfirm={() => {
              const result = confirmPhrase();
              if (!result.ok) return result.message;
              toast(result.message);
              setPanel("none");
              return null;
            }}
          />
        </div>
      ) : null}

      {panel === "none" ? (
        <>
          <SectionLabel icon={KeyRound} title="Passkeys">
            <ul className="grid gap-2 text-sm">
              <li className="flex min-h-11 items-center justify-between">
                <span>{account.passkeyLabel}</span>
                <span className="text-muted">This device</span>
              </li>
              {protection.devices.map((device) => (
                <li key={device.id} className="flex min-h-11 items-center justify-between">
                  <span>{device.label}</span>
                  <span className="text-muted">Added</span>
                </li>
              ))}
            </ul>
            <button type="button" onClick={() => setPanel("device")} className="mt-2 min-h-11 font-semibold text-primary">
              Add a second device
            </button>
            {account.address ? (
              <div className="mt-4">
                <p className="mb-2 text-sm text-muted">Code for a new device</p>
                <AccountCode value={account.address} />
                <p className="mt-2 text-center font-mono text-xs text-muted">{account.address}</p>
              </div>
            ) : null}
          </SectionLabel>

          <SectionLabel icon={Users} title="Recovery contacts">
            {flags.contacts ? (
              <ul className="grid gap-2 text-sm">
                {protection.contacts.map((person) => (
                  <li key={person.id}>
                    <span className="font-medium">{person.name}</span>
                    {person.reach ? <span className="text-muted"> · {person.reach}</span> : null}
                  </li>
                ))}
                <li className="text-muted">{protection.threshold} must agree</li>
              </ul>
            ) : (
              <p className="text-sm text-muted">Not set. Choose 2 or 3 people.</p>
            )}
            <button type="button" onClick={() => setPanel("contacts")} className="mt-2 min-h-11 font-semibold text-primary">
              {flags.contacts ? "Change recovery contacts" : "Choose recovery contacts"}
            </button>
          </SectionLabel>

          <SectionLabel icon={ScrollText} title="Recovery phrase">
            <p className="text-sm leading-6 text-muted">
              {flags.phrase
                ? "Written down. Billfold does not keep a copy, so the words cannot be shown again."
                : "Not set. Optional, and shown only once."}
            </p>
            {flags.phrase ? null : (
              <button type="button" onClick={() => setPanel("phrase")} className="mt-2 min-h-11 font-semibold text-primary">
                Create a recovery phrase
              </button>
            )}
          </SectionLabel>

          <SectionLabel icon={Bell} title="Recovery requests">
            {open.length === 0 ? (
              <p className="text-sm text-muted">None waiting.</p>
            ) : (
              <ul className="grid gap-4">
                {open.map((request) => {
                  const phase = requestPhase(request);
                  return (
                    <li key={request.id}>
                      <p className="font-medium">{request.method === "phrase" ? "Recovery phrase" : "Recovery contacts"}</p>
                      <p className="mt-1 text-sm text-muted">
                        {request.approvals.length} of {request.threshold} agreed
                        {phase === "ready" ? " · ready" : ""}
                      </p>
                      <ul className="mt-2 text-sm">
                        {request.approvals.map((approval) => (
                          <li key={`${approval.name}-${approval.at}`}>{approval.name} agreed</li>
                        ))}
                      </ul>
                      <div className="mt-2">
                        <WaitLine request={request} />
                      </div>
                      <button
                        type="button"
                        className="mt-2 min-h-11 font-semibold text-error"
                        onClick={() => {
                          const result = cancelRecovery(request.id);
                          toast(result.message);
                        }}
                      >
                        Cancel
                      </button>
                    </li>
                  );
                })}
              </ul>
            )}
          </SectionLabel>
          <Link to="/protect" className="mt-4 flex min-h-11 w-full items-center font-semibold text-primary">
            Open the checklist
          </Link>
          <Link to="/recover" className="flex min-h-11 w-full items-center text-sm font-semibold text-muted">
            Recover on a new device
          </Link>
        </>
      ) : null}
    </Screen>
  );
}
