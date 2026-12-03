# Shared Design Foundation (app and landing page look like one product)

The app and the landing page are separate projects on separate domains, but they must feel like the same brand. The way to guarantee that is one shared design package that both projects import. Nothing visual is defined twice.

## Identical in both (comes from the shared package)
- Color tokens, gradients, status text tokens (COLORS.md)
- Fonts: Onest 400 and 500, Geist Mono (TYPOGRAPHY.md)
- Icon library and style: Hugeicons Rounded Stroke, only through `icons.ts`
- Radius, spacing, border, and shadow tokens: buttons and inputs 12px, cards 20px, sheets 24px
- UI primitives: Button, Badge, Input, Switch, Tabs, Accordion rows, Tooltip, Skeleton
- Motion timings (150 to 300 ms) and the reduced-motion rule
- Logo files and the illustration style (unDraw, recolored)
- Copy tone: plain, short, no jargon

## Allowed to differ
- Layout and page structure (landing has sections, the app has screens and a bottom tab bar)
- Display type size (landing headlines can be larger, same family and weights)
- One decorative background on the landing hero (subtle grid or radial glow)
- Density: the app is compact, the landing has more white space

## Folder layout (one repository, two deployments)
```
billfold/
├── contracts/            (existing, do not touch)
├── design/               ← shared package "@billfold/design"
│   ├── tokens.css        (CSS variables, light and dark)
│   ├── tailwind.preset.ts
│   ├── fonts.css
│   ├── icons.ts          (the only file that imports the icon package)
│   ├── components/       (Button, Badge, Input, Switch, Tabs, ...)
│   ├── assets/           (logo SVGs, token and network icons)
│   └── README.md
├── app/                  (the wallet, deployed to the app domain)
└── landing/              (later, deployed to the main domain)
```
Two Vercel (or other host) projects point at `app/` and `landing/` with different root directories and different domains. The domains stay separate while the code is shared.

## Rules
- `design/` imports nothing from `app/` or `landing/`. No viem, no Circle SDK, no router, no API calls. It must be liftable into any project.
- Change a token, icon, or primitive in `design/` only. Never copy-paste styles into `app/` or `landing/`.
- App-only components (BalanceCard, ActionButton, TokenRow, ReceiptSheet) stay in `app/`, but they are built from the shared primitives and tokens.
- The landing preview uses real screenshots of the app, so the two always match.
- If npm workspaces cause trouble, fall back to `app/src/design/` with the same contents, and copy that folder when the landing project starts. Copies drift, so move to the shared package as soon as possible.
