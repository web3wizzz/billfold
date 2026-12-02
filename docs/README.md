# Billfold: Project Docs Index

Billfold is a portable Web3 wallet in the spirit of Google Wallet: passkey-based keys on Arc (no external wallet), USDC subscriptions, add funds by card, receipts and full transaction history. Installable PWA.

## Tooling
- Smart contracts: Arc Studio
- UI/UX: Cursor AI (Vite + React + TypeScript + Tailwind)
- Logo: AI image generator (prompt in LOGO.md)

## Files
| File | Purpose |
|---|---|
| COLORS.md | Palette, tokens, light and dark mode |
| TYPOGRAPHY.md | Fonts, scale, usage rules |
| DESIGN-PATTERNS.md | Layout, components, motion, accessibility |
| LOGO.md | Logo concept, rules, AI generation prompts |
| UX-FLOWS.md | Screens and user flows for the MVP |
| CURSOR-RULES.md | Paste into `.cursorrules` so Cursor follows all of the above |
| CONTRACT-CHANGE-REQUESTS.md | What the account must support before real cross-network moves |

Contract specs live at the repo root (`CONTRACT-INTERFACE.md`).

## Brand in one line
Trustworthy, calm, fast. A digital leather billfold: warm, personal, and secure, not a "crypto casino".

## Principles
1. Hide the blockchain. Say "Balance", "Subscriptions", "Receipts", not "gas", "allowance", "UserOp". Say "network", not "chain" or "bridge".
2. One primary action per screen.
3. Every payment ends in a receipt.
4. Mobile first, one-hand friendly.
