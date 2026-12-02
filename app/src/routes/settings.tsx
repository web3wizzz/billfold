import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { Shield } from "lucide-react";
import { Icon } from "@/components/billfold/icon";
import { useState } from "react";
import { toast } from "sonner";
import { ThemeToggle } from "@/components/billfold/theme-toggle";
import { Screen } from "@/components/billfold/chrome";
import { Sheet } from "@/components/billfold/sheets";
import { Switch } from "@/components/ui/switch";
import { truncateAddress } from "@/lib/billfold/format";
import { useBillfold } from "@/lib/billfold/store";

export const Route = createFileRoute("/settings")({ component: SettingsPage });

function SettingsPage() {
  const account = useBillfold((s) => s.account);
  const setTheme = useBillfold((s) => s.setTheme);
  const setNotifications = useBillfold((s) => s.setNotifications);
  const reset = useBillfold((s) => s.reset);
  const navigate = useNavigate();
  const [confirmReset, setConfirmReset] = useState(false);

  return (
    <Screen title="Settings">
      <section className="rounded-card border border-line bg-surface p-4">
        <p className="text-sm text-muted">Account</p>
        <p className="mt-1 font-mono text-sm">{truncateAddress(account.address)}</p>
        <button
          type="button"
          className="mt-2 flex min-h-11 items-center gap-2 text-sm font-semibold text-primary"
          onClick={() => {
            void navigator.clipboard.writeText(account.address);
            toast("Address copied");
          }}
        >
          <Icon name="copy" size={18} />
          Copy address
        </button>
      </section>

      <section className="mt-4 rounded-card border border-line bg-surface p-4">
        <div className="flex items-center gap-3">
          <Shield size={18} className="text-primary" aria-hidden="true" />
          <div>
            <p className="font-semibold">Security center</p>
            <p className="text-sm text-muted">Passkey · {account.passkeyLabel}</p>
          </div>
        </div>
        <Link to="/security" className="mt-3 flex min-h-11 w-full items-center gap-3 text-left text-sm font-semibold text-primary">
          <Shield size={18} aria-hidden="true" />
          <span className="flex-1">Passkeys, recovery contacts, requests</span>
          <Icon name="arrow-right-01" size={18} className="text-muted" />
        </Link>
      </section>

      <section className="mt-4 rounded-card border border-line bg-surface p-4">
        <div className="flex min-h-11 items-center justify-between gap-3">
          <span className="flex items-center gap-3 font-medium">
            <Icon name="notification" size={18} className="text-primary" />
            Notifications
          </span>
          <Switch
            checked={account.notifications}
            onCheckedChange={setNotifications}
            aria-label="Notifications"
          />
        </div>
        <p className="mt-4 mb-2 text-sm font-medium text-muted">Theme</p>
        <ThemeToggle value={account.theme} onChange={setTheme} />
      </section>

      <nav className="mt-4 overflow-hidden rounded-card border border-line bg-surface">
        <Link to="/card" className="flex min-h-11 items-center gap-3 border-b border-line px-4">
          <Icon name="card" size={18} className="text-primary" />
          <span className="flex-1 font-medium">Virtual card</span>
          <Icon name="arrow-right-01" size={18} className="text-muted" />
        </Link>
        <Link to="/merchant" className="flex min-h-11 items-center gap-3 px-4">
          <Icon name="shop" size={18} className="text-primary" />
          <span className="flex-1 font-medium">Merchant desk</span>
          <Icon name="arrow-right-01" size={18} className="text-muted" />
        </Link>
      </nav>

      <p className="mt-6 text-sm leading-6 text-muted">
        Card top-ups and the virtual card are simulated on this device so you can try the full flow.
      </p>
      <button
        type="button"
        className="mt-3 flex min-h-11 items-center gap-2 font-semibold text-error"
        onClick={() => setConfirmReset(true)}
      >
        <Icon name="rotate-left" size={18} />
        Reset this device
      </button>

      <Sheet open={confirmReset} title="Reset this device?" onClose={() => setConfirmReset(false)}>
        <p className="text-sm leading-6 text-muted">
          Your balance, plans, and receipts on this device will be cleared. This cannot be undone.
        </p>
        <div className="mt-4 grid gap-2">
          <button
            type="button"
            className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-button bg-error px-4 font-semibold text-on-primary"
            onClick={() => {
              reset();
              setConfirmReset(false);
              toast("This device was reset");
              void navigate({ to: "/" });
            }}
          >
            <Icon name="rotate-left" size={18} />
            Reset this device
          </button>
          <button type="button" onClick={() => setConfirmReset(false)} className="min-h-11 font-medium text-muted">
            Keep it
          </button>
        </div>
      </Sheet>
    </Screen>
  );
}
