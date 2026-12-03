import { Button, LogoMark, Accordion, AccordionRow } from "@billfold/design";
import { PREVIEW_MEDIA } from "./preview";
import { APP_URL, socials } from "./content";

function AppPreview() {
  return (
    <div className="mx-auto mt-12 w-[280px] overflow-hidden rounded-[32px] border-8 border-surface-raised bg-surface shadow-sm">
      <div className="flex h-[520px] items-center justify-center bg-primary-soft p-8 text-center">
        {PREVIEW_MEDIA ? (
          PREVIEW_MEDIA.type === "image" ? (
            <img src={PREVIEW_MEDIA.src} alt="App preview" className="h-full w-full object-cover" />
          ) : (
            <video src={PREVIEW_MEDIA.src} className="h-full w-full object-cover" muted playsInline />
          )
        ) : (
          <div>
            <LogoMark size={48} />
            <p className="mt-4 text-sm text-muted">App preview coming soon</p>
          </div>
        )}
      </div>
    </div>
  );
}

export default function App() {
  return (
    <div className="min-h-screen bg-bg text-ink">
      <a href="#main" className="sr-only focus:not-sr-only focus:absolute focus:z-50 focus:bg-primary focus:p-2 focus:text-on-primary">
        Skip to content
      </a>

      <header className="sticky top-4 z-40 mx-auto flex max-w-5xl items-center justify-between rounded-full bg-surface/90 px-4 py-3 shadow-sm backdrop-blur-none">
        <div className="flex items-center gap-2">
          <LogoMark size={28} />
          <span className="font-medium">Billfold</span>
        </div>
        <nav className="hidden items-center gap-6 md:flex">
          <a href="#how-it-works" className="text-sm hover:text-primary">How it works</a>
          <a href="#faq" className="text-sm hover:text-primary">FAQ</a>
        </nav>
        <a href={APP_URL}>
          <Button className="min-h-11 min-w-[120px]">Try the app</Button>
        </a>
      </header>

      <main id="main">
        {/* Hero */}
        <section className="relative overflow-hidden px-6 pb-0 pt-20 text-center">
          <div className="pointer-events-none absolute inset-x-0 bottom-0 h-64 opacity-40" style={{ background: "radial-gradient(ellipse at bottom, var(--primary-soft), transparent)" }} />
          <h1 className="font-display text-4xl font-medium leading-tight sm:text-5xl">
            Your money,<br />in one calm place.
          </h1>
          <p className="mx-auto mt-4 max-w-md text-base text-muted sm:text-lg">
            Subscriptions, receipts, and payments.<br />
            Add funds by card.<br />
            Every charge ends in a receipt.
          </p>
          <div className="mt-8 flex flex-col items-center gap-3 sm:flex-row sm:justify-center">
            <a href={APP_URL}><Button>Try the app</Button></a>
            <a href="#how-it-works" className="text-sm font-medium text-primary underline-offset-4 hover:underline">See how it works</a>
          </div>
          <p className="mt-4 text-xs text-muted">Testnet demo. No real money yet.</p>
          <div className="relative -mb-16">
            <AppPreview />
          </div>
        </section>

        {/* Problem */}
        <section className="mx-auto max-w-3xl px-6 py-24 text-center">
          <h2 className="text-2xl font-medium">Payments that feel complicated</h2>
          <p className="mt-4 text-muted">You want to pay for something. You should not need to think about networks, fees, or seed phrases.</p>
          <div className="mx-auto mt-8 h-32 w-32 rounded-card bg-primary-soft" aria-hidden />
        </section>

        {/* How it works / Bento */}
        <section id="how-it-works" className="mx-auto max-w-5xl px-6 py-16">
          <p className="text-center text-sm text-muted">One calm place for everyday payments</p>
          <div className="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <div className="rounded-card bg-surface p-6 sm:col-span-2 sm:row-span-2 lg:col-span-2">
              <h3 className="text-lg font-medium">Passkey signup</h3>
              <p className="mt-2 text-sm text-muted">Create your Billfold with Face ID or fingerprint. No seed phrase.</p>
            </div>
            <div className="rounded-card bg-surface p-6">
              <h3 className="text-lg font-medium">Add funds by card</h3>
              <p className="mt-2 text-sm text-muted">Top up with a debit or credit card. Balance updates immediately.</p>
            </div>
            <div className="rounded-card bg-surface p-6">
              <h3 className="text-lg font-medium">Subscriptions</h3>
              <p className="mt-2 text-sm text-muted">See what is active and what is next. Cancel anytime.</p>
            </div>
            <div className="rounded-card bg-surface p-6 sm:col-span-2">
              <h3 className="text-lg font-medium">Receipts</h3>
              <p className="mt-2 text-sm text-muted">Every payment ends with a clear receipt. Amount, merchant, date, and status.</p>
            </div>
          </div>
        </section>

        {/* FAQ */}
        <section id="faq" className="mx-auto max-w-xl px-6 py-16">
          <h2 className="mb-8 text-center text-2xl font-medium">FAQ</h2>
          <Accordion type="single" collapsible>
            <AccordionRow value="1" trigger="What is Billfold?">
              A digital billfold for subscriptions, receipts, and payments. Passkey secure. No crypto jargon.
            </AccordionRow>
            <AccordionRow value="2" trigger="How do I add money?">
              With a debit or credit card. No exchanges.
            </AccordionRow>
            <AccordionRow value="3" trigger="What happens if I lose my phone?">
              UNVERIFIED: Recovery depends on how sign-in is set up. We will document this clearly before mainnet.
            </AccordionRow>
            <AccordionRow value="4" trigger="Can I cancel a subscription?">
              Yes. Cancel anytime. No future charges.
            </AccordionRow>
            <AccordionRow value="5" trigger="Is this real money?">
              This is a testnet demo. No real money yet.
            </AccordionRow>
            <AccordionRow value="6" trigger="Where does my money go?">
              Your balance stays in your Billfold. You control it.
            </AccordionRow>
          </Accordion>
        </section>

        {/* CTA */}
        <section className="px-6 py-20 text-center" style={{ background: "radial-gradient(ellipse at bottom, var(--primary-soft), transparent)" }}>
          <h2 className="text-3xl font-medium">Ready when you are</h2>
          <p className="mt-2 text-muted">Create your Billfold in seconds.</p>
          <div className="mt-6">
            <a href={APP_URL}><Button>Try the app</Button></a>
          </div>
        </section>
      </main>

      <footer className="border-t border-line px-6 py-12">
        <div className="mx-auto max-w-5xl">
          <div className="flex items-center gap-2">
            <LogoMark size={24} />
            <span className="font-medium">Billfold</span>
          </div>
          <p className="mt-2 text-sm text-muted">A digital leather billfold. Warm, personal, secure.</p>
          {socials.length > 0 && <div className="mt-4 flex gap-4">{/* social icons */}</div>}
          <div className="mt-8 grid gap-6 text-sm sm:grid-cols-3">
            <div>
              <p className="font-medium">Product</p>
              <p className="mt-2 text-muted">How it works</p>
            </div>
            <div>
              <p className="font-medium">Company</p>
              <p className="mt-2 text-muted">About</p>
              <p className="text-muted">Contact</p>
            </div>
            <div>
              <p className="font-medium">Legal</p>
              <p className="mt-2 text-muted">Terms</p>
              <p className="text-muted">Privacy</p>
              <p className="text-muted">Cookies</p>
            </div>
          </div>
          <p className="mt-12 text-center text-4xl font-medium text-primary-soft">Billfold</p>
        </div>
      </footer>
    </div>
  );
}
