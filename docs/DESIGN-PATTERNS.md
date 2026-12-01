# Billfold Design Patterns

**Style:** Clean, card-based, Material-3-inspired (like Google Wallet) with deep indigo-violet gradients and a warm peach accent. Rounded, spacious, calm.

## Layout
- Mobile first, max content width 480px centered on desktop.
- 4px spacing grid (4, 8, 12, 16, 24, 32).
- Page padding 16px; card padding 16 to 20px.
- Bottom tab bar with 4 tabs: **Wallet, Subscriptions, Activity, Settings**.
- Floating or prominent primary action: **Pay / Send / Add funds**.

## Shape and elevation
- Radius: cards 20px, buttons 14px, inputs 12px, chips 999px.
- Shadows are soft and low: `0 1px 2px rgba(21,14,51,.06), 0 8px 24px rgba(21,14,51,.06)`.
- Prefer borders plus subtle shadow over heavy shadows.

## Core components
1. **Balance card:** large USDC balance, Wallet gradient (see COLORS.md), buttons: Add funds, Send, Receive.
2. **Pass cards (Google Wallet style):** subscriptions and receipts as stackable cards, tap to expand.
3. **Subscription card:** merchant logo, plan name, amount per interval, next charge date, status chip, Cancel action.
4. **Transaction row:** icon, merchant or label, amount (green in, ink out), time, status. Tap opens receipt.
5. **Receipt sheet:** bottom sheet with amount, merchant, date, status, network fee, tx hash (mono, copy, explorer link), Download PDF.
6. **Approval sheet:** merchant, amount, interval, "You can cancel anytime", Face ID confirm.
7. **Empty states:** friendly illustration plus one clear action.
8. **Toasts:** bottom, short, with undo where possible.

## Interaction patterns
- Passkey (Face ID or fingerprint) for every signing action.
- Bottom sheets for confirmations instead of full page navigation.
- Optimistic UI: show "Pending" immediately, update on confirmation.
- Skeleton loaders, never blank screens.
- Pull to refresh on Wallet and Activity.
- Destructive actions (Cancel subscription) need a confirm step with plain-language consequences.

## Language and microcopy
| Avoid | Use |
|---|---|
| Gas fee | Network fee (or "Free" if sponsored) |
| Allowance / approve | Allow Netflix to charge up to $15/month |
| Smart account | Your Billfold account |
| Tx hash | Receipt ID |
| Revoke | Cancel subscription |

## Motion
- 150 to 250ms ease-out for most transitions; sheets slide up 250ms.
- Success: small check animation on the receipt.
- Respect `prefers-reduced-motion`.

## Accessibility
- Touch targets at least 44x44px.
- AA contrast, visible focus rings (2px primary).
- Labels on all icons; support screen readers and dynamic text size.

## Icons and imagery
- Lucide icons, 1.75px stroke, rounded.
- Merchant logos in circular 40px frames.
- No stock crypto imagery (coins, rockets, neon grids).

## Tech
Vite, React, TypeScript, Tailwind, shadcn/ui (customized to the tokens above), Framer Motion for sheets, installable PWA with manifest, theme-color `#1B1040`.
