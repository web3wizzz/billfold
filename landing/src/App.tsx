import { Button, LogoMark, Badge } from "@billfold/design";

export default function App() {
  return (
    <div className="min-h-screen bg-bg text-ink">
      {/* Subtle hero background allowed by the design foundation */}
      <div
        className="pointer-events-none absolute inset-x-0 top-0 h-[640px] opacity-60"
        style={{ background: "var(--grad-splash)" }}
        aria-hidden
      />

      <header className="relative z-10 mx-auto flex max-w-5xl items-center justify-between px-6 py-6">
        <div className="flex items-center gap-2">
          <LogoMark size={32} inverted />
          <span className="text-lg font-medium text-white">Billfold</span>
        </div>
        <a href="#create" className="text-sm font-medium text-white/90 hover:text-white">
          Open app
        </a>
      </header>

      <main className="relative z-10">
        <section className="mx-auto max-w-3xl px-6 pb-20 pt-16 text-center text-white">
          <Badge className="mb-6 bg-white/10 text-white">Passkey secure</Badge>
          <h1 className="font-display text-4xl leading-tight font-medium tracking-tight sm:text-5xl">
            Your money, in one calm place.
          </h1>
          <p className="mx-auto mt-5 max-w-xl text-lg text-white/80">
            Subscriptions, receipts, and payments. Add funds by card. Every charge ends in a receipt. No crypto jargon.
          </p>
          <div className="mt-8 flex flex-col items-center gap-3 sm:flex-row sm:justify-center">
            <a href="#create">
              <Button className="min-w-[200px]">Create your Billfold</Button>
            </a>
            <a href="#how" className="text-sm font-medium text-white/80 underline-offset-4 hover:underline">
              See how it works
            </a>
          </div>
        </section>

        <section id="how" className="mx-auto max-w-5xl px-6 py-16">
          <h2 className="text-center text-2xl font-medium text-ink">How it works</h2>
          <div className="mt-10 grid gap-6 sm:grid-cols-3">
            {[
              {
                title: "Create with a passkey",
                body: "Face ID or fingerprint. No seed phrase. Your account is ready in seconds.",
              },
              {
                title: "Add funds by card",
                body: "Top up with a debit or credit card. Balance updates immediately.",
              },
              {
                title: "Subscribe and get a receipt",
                body: "Approve once. Every charge creates a clear receipt you can share or download.",
              },
            ].map((step) => (
              <div key={step.title} className="rounded-card bg-surface p-6 shadow-sm">
                <h3 className="text-lg font-medium">{step.title}</h3>
                <p className="mt-2 text-sm text-muted">{step.body}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="mx-auto max-w-5xl px-6 py-16">
          <h2 className="text-center text-2xl font-medium">Built for everyday payments</h2>
          <div className="mt-10 grid gap-6 sm:grid-cols-2">
            <div className="rounded-card border border-line bg-surface p-6">
              <h3 className="text-lg font-medium">Subscriptions</h3>
              <p className="mt-2 text-sm text-muted">
                See what’s active, what’s next, and cancel anytime. No surprise charges.
              </p>
            </div>
            <div className="rounded-card border border-line bg-surface p-6">
              <h3 className="text-lg font-medium">Receipts</h3>
              <p className="mt-2 text-sm text-muted">
                Every payment ends with a clear receipt. Amount, merchant, date, and status.
              </p>
            </div>
            <div className="rounded-card border border-line bg-surface p-6">
              <h3 className="text-lg font-medium">Add funds by card</h3>
              <p className="mt-2 text-sm text-muted">
                No exchanges. No wallet apps. Just a card and your balance.
              </p>
            </div>
            <div className="rounded-card border border-line bg-surface p-6">
              <h3 className="text-lg font-medium">Calm by design</h3>
              <p className="mt-2 text-sm text-muted">
                One primary action per screen. Plain language. Feels like Google Wallet, not a casino.
              </p>
            </div>
          </div>
        </section>

        <section id="create" className="mx-auto max-w-3xl px-6 py-20 text-center">
          <h2 className="text-3xl font-medium">Ready when you are</h2>
          <p className="mx-auto mt-3 max-w-md text-muted">
            Create your Billfold in seconds. Your money stays yours.
          </p>
          <div className="mt-8">
            <Button className="min-w-[220px]">Create your Billfold</Button>
          </div>
        </section>
      </main>

      <footer className="border-t border-line py-8 text-center text-sm text-muted">
        <div className="flex items-center justify-center gap-2">
          <LogoMark size={20} />
          <span>Billfold</span>
        </div>
        <p className="mt-2">A digital leather billfold. Warm, personal, secure.</p>
      </footer>
    </div>
  );
}
