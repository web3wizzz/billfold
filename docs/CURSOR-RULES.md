# Cursor Rules for Billfold (paste into .cursorrules)

You are building Billfold, a mobile-first Web3 wallet PWA on Arc. Follow the docs in /docs (COLORS.md, TYPOGRAPHY.md, DESIGN-PATTERNS.md, UX-FLOWS.md).

## Stack
Vite, React, TypeScript, Tailwind, shadcn/ui, Framer Motion, Lucide icons, viem for chain calls.

## Rules
- Use only the color tokens and gradients in COLORS.md (Violet Dusk + Peach) via CSS variables and Tailwind theme extension. No hardcoded hex in components. Balance card uses --grad-wallet; virtual card uses --grad-card.
- Fonts: Plus Jakarta Sans (headings), Inter (body), JetBrains Mono (addresses, hashes).
- Mobile first at 375px, max-width 480px on desktop, bottom tab bar navigation.
- Radius: cards 20px, buttons 14px, inputs 12px.
- Never show blockchain jargon in UI text. Use the microcopy table in DESIGN-PATTERNS.md.
- All amounts: tabular numbers, USDC with 2 decimals.
- Every payment produces a receipt visible in Activity.
- Use bottom sheets for confirmations; passkey confirm for signing.
- Support light and dark mode.
- Accessibility: 44px touch targets, labels, focus rings, reduced motion.
- Keep components small, typed, and in /src/components; screens in /src/screens; chain logic in /src/lib/chain.
- Mock the card on-ramp and virtual card behind a service interface so real providers can replace them.
