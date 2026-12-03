# Billfold Unslop Rules and Resource Picks

Source: the "Unslop your AI-coded website" webinar recap (Naheem and Cybersmith, 11 Nov 2026). These rules apply to the app now and to the landing page later. The app and the landing page are separate projects on separate domains: the app comes first, and sections 5 and 6 (landing order and copy) are for the later landing project. Where this file conflicts with an older doc, this file wins.

## 1. What to avoid (the slop list)
- Gradients and transparency everywhere; gradient text; glass or blur effects
- Heavy font weights; the default Inter look
- The default icon set everyone uses
- Image on one side, text on the other; a pill badge above the headline
- Six identical feature cards with gradient icon squares
- Fake stats (1M+, 99.9%, 24/7), fake testimonials, fake logos
- A card for every FAQ question
- Hover shadows on buttons
- Headings that wrap onto three or more lines
- Mixing icon sets or animation libraries

## 2. Decisions for Billfold
| Area | Pick | Why |
|---|---|---|
| Font | Onest (400, 500) + Geist Mono | One family, weight capped at medium. Test the `₦` glyph. |
| Icons | **Hugeicons, free Rounded Stroke set** (`@hugeicons/react` + `@hugeicons/core-free-icons`; confirm package names in their docs) | Rounded icons match our 12 to 20px radii. Lucide is the AI default. Fallback: Phosphor (MIT license, six weights). |
| Icon wiring | One file `src/components/icons.ts` that maps semantic names (send, receive, eyeOpen, eyeClosed, bell, notes) to library icons | Swapping libraries later is a one-file change. No other file imports an icon package. |
| Brand logos | `react-icons` for the Google "G" only | Deck: still handy for brand logos. |
| Components | shadcn/ui base, plus **one** animated-parts library: React Bits (backgrounds, landing only) | Deck: use one library for animated parts. |
| Motion | `motion` (motion.dev, successor of Framer Motion) | 150 to 300 ms, on things people touch only. |
| Success animation | Lottie (LottieFiles) or Rive, one small check animation | Receipt moment only. |
| Illustrations | unDraw, recolored to our palette (editable colors); Storyset or Open Peeps as alternatives | Stock pictures in someone else's colors are a tell. |
| Color checks | WebAIM Contrast Checker, Radix Colors, OKLCH picker, Realtime Colors | Run every text and background pair. Done for the current palette, see COLORS.md. |
| Inspiration | **Mobbin and Refero** for wallet and payment app screens; **Land-book, Godly, Saaspo** for landing sections; Pinterest and Dribbble for boards | Search by section ("bento grid", "bottom sheet", "send money flow"), not by whole page. |

## 3. Design-system page first
Build `/design-system` (a real screen in the app) before any other screen. It shows: color tokens with names, type scale, spacing and radius, buttons, inputs, switch, segmented control, tabs, chips and status badges, icons, cards (balance card, subscription card, transaction row), bottom sheet, toast, empty state, skeleton. Every later screen only uses what is on this page. Change a token here first and the app follows.

## 4. Component rules
- **Radius:** buttons and inputs 12px, cards 20px, sheets 24px at the top. Pick these and never mix.
- **Buttons:** primary is solid Violet. Secondary is a solid tint (`--primary-soft`). No hover shadows. Press state: scale 0.98. Icon inside buttons may nudge 2px on hover.
- **Action buttons on the balance card:** solid tint circles, not glass.
- **Bottom navigation:** custom, with a clear active state (filled icon + label color), not a default tab bar.
- **Icons:** one library, one style (Rounded Stroke), 1.5 to 1.75 stroke, sizes 20 and 24.
- **Status:** icon + text label + soft background, using the text tokens in COLORS.md.

## 5. Landing page order (for the later, separate landing project)
1. **Header:** floating pill with logo, two links, "Try the app" (a link to the app domain, set by one constant).
2. **Hero:** two-line headline, subtitle of three lines at most, two buttons, the app preview peeking up from the bottom (phone frame cropped by the section edge). Soft background: one subtle grid or one radial glow from the bottom, nothing else. No pill badge, no gradient text. A small plain line "Testnet demo. No real money yet." under the buttons.
3. **Trust:** skip. No customers yet, no fake logos.
4. **Problem:** one short section with an illustration (copy in `copy/problem.md`).
5. **Solution:** bento grid, four cards of different sizes, each with a small illustration and one short line (copy in `copy/solution-bento.md`).
6. **Pricing:** skip.
7. **FAQ:** one narrow centered column, plain rows with a plus sign, dividers only, one answer open at a time, six questions at most.
8. **CTA:** centered, two lines, one button, reuse the hero background.
9. **Footer:** tagline, up to three link columns (Product, Company, Legal), social icons under the logo, large wordmark.

Check mobile one section at a time: "Hero section: make this more responsive on mobile and tablet without changing the desktop layout." Repeat for each section.

## 6. Copy first, then humanize
- Section copy lives in `docs/copy/*.md`. The agent reads the text from those files and never invents copy.
- Run the Humanizer skill (github.com/blader/humanizer) over every copy file before building.
- Read each section as the audience would. If they would be confused, rewrite it.

## 7. Agent skills to install (if your builder supports skills; otherwise paste section 1 to 4 into AGENTS.md)
| Skill | Install | Use |
|---|---|---|
| Jakub Krehel: better-ui, better-typography, better-colors, better-layout, better-accessibility, better-writing, interface-review | `npx skills add jakubkrehel/skills` | One polish pass per area, then a full audit |
| Emil Kowalski: animation, choreograph, gestures, mobile-native, break-ui | `npx skills@latest add emilkowalski/skills` | Sheets, drag, native feel on phones; break-ui tests long names and empty lists |
| Impeccable | impeccable.style | Anti-slop design rules |
| Humanizer | github.com/blader/humanizer | Strips AI-sounding copy |
| UI Skills directory | ui-skills.com | Find more |
Read each README for the current skill list; they change often. Check each skill's license.

## 8. Borrow the polish, not the page
Look (Mobbin, Refero, Land-book) → Capture (screenshot, or code from 21st.dev or React Bits) → Describe (cards, tags, colors, shadows) → Constrain ("layout only; text from docs/copy, colors from COLORS.md, icons from icons.ts").

## 9. Checks before calling a screen done
- Heading two lines or fewer, no weight above 500, no color outside tokens, no gradient with more than two colors.
- Long names, empty lists, and 0 balances look fine (break-ui style test).
- Light and dark mode, 375px and desktop, keyboard and screen reader labels.
- Every "Coming soon" or "Sample data" label still shows.
