import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useEffect } from "react";
import { Logo } from "@/components/billfold/chrome";
import { SlideToConfirm } from "@/components/billfold/SlideCommit";
import { useBillfold } from "@/lib/billfold/store";

export const Route = createFileRoute("/")({ component: Welcome });

function Welcome() {
  const onboarded = useBillfold((s) => s.account.onboarded);
  const hydrated = useBillfold((s) => s.hasHydrated);
  const onboard = useBillfold((s) => s.onboard);
  const navigate = useNavigate();

  useEffect(() => {
    if (!hydrated || !onboarded) return;
    const next = sessionStorage.getItem("billfold-next");
    sessionStorage.removeItem("billfold-next");
    void navigate({ to: next === "protect" ? "/protect" : "/wallet" });
  }, [hydrated, onboarded, navigate]);

  if (hydrated && onboarded) return null;

  return (
    <div className="grad-splash min-h-dvh">
      <main className="app-shell flex min-h-dvh flex-col px-6 py-10">
        <Logo inverted word />
        <div className="mt-auto">
          <h1 className="font-display text-4xl leading-tight font-extrabold">Create your Billfold</h1>
          <p className="mt-3 max-w-sm text-base leading-6 text-white/80">
            A wallet you unlock on this device. Balances, subscriptions, and a receipt for every payment.
          </p>
          <div className="mt-8">
            <SlideToConfirm
              tone="splash"
              label="Slide to create"
              doneLabel="Ready"
              errorLabel="Not completed"
              height={56}
              radius={28}
              holdMs={1200}
              onConfirm={() => new Promise((resolve) => window.setTimeout(resolve, 280))}
              onDone={() => {
                window.setTimeout(() => {
                  sessionStorage.setItem("billfold-next", "protect");
                  onboard();
                  void navigate({ to: "/protect" });
                }, 650);
              }}
            />
            <p className="mt-3 text-center text-sm text-white/70">Secured by your face. You'll set up recovery next.</p>
            <Link to="/recover" className="mt-4 inline-flex min-h-11 w-full items-center justify-center text-sm font-semibold text-white">
              Recover account
            </Link>
          </div>
        </div>
      </main>
    </div>
  );
}