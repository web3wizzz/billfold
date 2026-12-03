import { Button, LogoMark, Accordion, AccordionRow } from "@billfold/design";
import { PREVIEW_MEDIA } from "./preview";
import { APP_URL } from "./content";

function AppPreview() {
  return (
    <div className="mx-auto h-[520px] w-[280px] overflow-hidden rounded-sheet border-8 border-surface-raised bg-surface">
      <div className="flex h-full items-center justify-center bg-primary-soft p-8 text-center">
        {PREVIEW_MEDIA ? (
          PREVIEW_MEDIA.type === "image" ? (
            <img src={PREVIEW_MEDIA.src} alt="Billfold app preview" className="h-full w-full object-cover" />
          ) : (
            <video src={PREVIEW_MEDIA.src} aria-label="Billfold app preview" className="h-full w-full object-cover" muted playsInline />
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

      <header className="sticky top-3 z-40 mx-3 flex max-w-5xl items-center justify-between rounded-full border border-line bg-surface px-4 py-3 sm:mx-6 lg:mx-auto">
        <div className="flex items-center gap-2">
          <LogoMark size={28} />
          <span className="font-medium">Billfold</span>
        </div>
        <nav aria-label="Main navigation" className="hidden items-center gap-6 md:flex">
          <a href="#how-it-works" className="text-sm hover:text-primary">How it works</a>
          <a href="#faq" className="text-sm hover:text-primary">FAQ</a>
        </nav>
        <a href={APP_URL} aria-label="Try the app">
          <Button className="min-h-10 min-w-[112px] w-auto px-4">Try the app</Button>
        </a>
      </header>

      <main id="main">
        {/* Hero */}
        <section className="relative isolate overflow-hidden px-5 pb-0 pt-20 text-center sm:px-6 sm:pt-28">
          <div className="billfold-atmosphere pointer-events-none absolute inset-0" aria-hidden="true" />
          <h1 className="relative font-display text-4xl font-medium leading-[1.08] sm:text-6xl">
            <span className="block">Your money,</span>
            <span className="block">in one calm place.</span>
          </h1>
          <p className="relative mx-auto mt-5 max-w-[34rem] text-base leading-6 text-muted sm:text-lg sm:leading-7">
            <span className="block">Subscriptions, receipts, and payments.</span>
            <span className="block">Add funds by card.</span>
            <span className="block">Every charge ends in a receipt.</span>
          </p>
          <div className="relative mt-8 flex flex-col items-center justify-center gap-3 sm:flex-row">
            <a href={APP_URL} className="w-full sm:w-auto"><Button className="w-full sm:w-auto">Try the app</Button></a>
            <a href="#how-it-works" className="w-full sm:w-auto"><Button variant="soft" className="w-full sm:w-auto">How it works</Button></a>
          </div>
          <p className="relative mt-4 text-sm text-muted">Testnet demo. No real money yet.</p>
          <div className="relative mx-auto mt-12 h-[340px] w-full max-w-[360px] overflow-hidden sm:h-[390px]">
            <AppPreview />
          </div>
        </section>

        {/* Problem */}
        <section className="mx-auto max-w-3xl px-5 py-20 text-center sm:px-6 sm:py-28">
          <h2 className="text-2xl font-medium sm:text-3xl">Payments that feel complicated</h2>
          <p className="mx-auto mt-4 max-w-[42rem] leading-7 text-muted">You want to pay for something. You should not need to think about networks, fees, or seed phrases.</p>
        </section>

        {/* How it works / Bento */}
        <section id="how-it-works" className="mx-auto max-w-5xl scroll-mt-24 px-5 py-16 sm:px-6 sm:py-20">
          <p className="text-center text-sm text-muted">One calm place for everyday payments</p>
          <div className="mt-10 grid gap-3 md:grid-cols-12 md:auto-rows-[168px] lg:auto-rows-[184px]">
            <div className="flex min-h-44 flex-col justify-between rounded-card border border-line bg-surface p-5 md:col-start-1 md:col-span-6 md:row-start-1 md:row-span-2 sm:p-6">
              <h3 className="text-lg font-medium">Passkey signup</h3>
              <p className="mt-6 max-w-sm text-sm leading-6 text-muted">Create your Billfold with Face ID or fingerprint. No seed phrase.</p>
            </div>
            <div className="flex min-h-40 flex-col justify-between rounded-card border border-line bg-surface p-5 md:col-start-7 md:col-span-6 md:row-start-1 sm:p-6">
              <h3 className="text-lg font-medium">Add funds by card</h3>
              <p className="mt-6 max-w-sm text-sm leading-6 text-muted">Top up with a debit or credit card. Balance updates immediately.</p>
            </div>
            <div className="flex min-h-36 flex-col justify-between rounded-card border border-line bg-surface p-5 md:col-start-1 md:col-span-3 md:row-start-2 sm:p-6">
              <h3 className="text-lg font-medium">Subscriptions</h3>
              <p className="mt-6 max-w-sm text-sm leading-6 text-muted">See what is active and what is next. Cancel anytime.</p>
            </div>
            <div className="flex min-h-40 flex-col justify-between rounded-card border border-line bg-surface p-5 md:col-start-4 md:col-span-9 md:row-start-2 sm:p-6">
              <h3 className="text-lg font-medium">Receipts</h3>
              <p className="mt-6 max-w-sm text-sm leading-6 text-muted">Every payment ends with a clear receipt. Amount, merchant, date, and status.</p>
            </div>
          </div>
        </section>

        {/* FAQ */}
        <section id="faq" className="mx-auto max-w-xl scroll-mt-24 px-5 py-16 sm:px-6 sm:py-20">
          <h2 className="mb-8 text-center text-2xl font-medium">FAQ</h2>
          <Accordion type="single" collapsible>
            <AccordionRow value="what-is-billfold" title="What is Billfold?">
              A digital billfold for subscriptions, receipts, and payments. Passkey secure. No crypto jargon.
            </AccordionRow>
            <AccordionRow value="add-money" title="How do I add money?">
              With a debit or credit card. No exchanges.
            </AccordionRow>
            <AccordionRow value="lose-phone" title="What happens if I lose my phone?">
              UNVERIFIED: Recovery depends on how sign-in is set up. We will document this clearly before mainnet.
            </AccordionRow>
            <AccordionRow value="cancel-subscription" title="Can I cancel a subscription?">
              Yes. Cancel anytime. No future charges.
            </AccordionRow>
            <AccordionRow value="real-money" title="Is this real money?">
              This is a testnet demo. No real money yet.
            </AccordionRow>
            <AccordionRow value="where-money-goes" title="Where does my money go?">
              Your balance stays in your Billfold. You control it.
            </AccordionRow>
          </Accordion>
        </section>

        {/* CTA */}
        <section className="relative isolate overflow-hidden px-5 py-20 text-center sm:px-6 sm:py-24">
          <div className="billfold-atmosphere pointer-events-none absolute inset-0" aria-hidden="true" />
          <h2 className="relative text-3xl font-medium">Ready when you are</h2>
          <p className="relative mt-2 text-muted">Create your Billfold in seconds.</p>
          <div className="relative mt-6">
            <a href={APP_URL}><Button className="w-full sm:w-auto">Try the app</Button></a>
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
          <div className="mt-10 grid gap-8 text-sm sm:grid-cols-3">
            <div>
              <p className="font-medium">Product</p>
              <a href="#how-it-works" className="mt-3 block text-muted hover:text-primary">How it works</a>
              <a href="#faq" className="mt-2 block text-muted hover:text-primary">FAQ</a>
            </div>
            <div>
              <p className="font-medium">Company</p>
              <p className="mt-3 text-muted">About</p>
              <p className="mt-2 text-muted">Contact</p>
            </div>
            <div>
              <p className="font-medium">Legal</p>
              <p className="mt-3 text-muted">Terms</p>
              <p className="mt-2 text-muted">Privacy</p>
              <p className="mt-2 text-muted">Cookies</p>
            </div>
          </div>
          <p className="mt-16 break-words text-center text-5xl font-medium text-primary sm:text-7xl">Billfold</p>
        </div>
      </footer>
    </div>
  );
}
