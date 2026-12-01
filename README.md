# Billfold

A portable Web3 wallet in the spirit of Google Wallet: passkey-based keys on Arc (no external wallet), USDC subscriptions, add funds by card, receipts and full transaction history. Installable PWA.

Trustworthy, calm, fast. A digital leather billfold: warm, personal, and secure, not a crypto casino.

## Principles
1. Hide the blockchain. Say "Balance", "Subscriptions", "Receipts", not "gas", "allowance", "UserOp".
2. One primary action per screen.
3. Every payment ends in a receipt.
4. Mobile first, one-hand friendly.

## Tooling
- Smart contracts: Arc Studio
- UI/UX: Cursor AI (Vite + React + TypeScript + Tailwind)
- Logo: AI image generator (prompt in [docs/LOGO.md](docs/LOGO.md))

## Docs
| File | Purpose |
|---|---|
| [docs/README.md](docs/README.md) | Design system index |
| [docs/COLORS.md](docs/COLORS.md) | Palette, tokens, light and dark mode |
| [docs/TYPOGRAPHY.md](docs/TYPOGRAPHY.md) | Fonts, scale, usage rules |
| [docs/DESIGN-PATTERNS.md](docs/DESIGN-PATTERNS.md) | Layout, components, motion, accessibility |
| [docs/LOGO.md](docs/LOGO.md) | Logo concept, rules, AI generation prompts |
| [docs/UX-FLOWS.md](docs/UX-FLOWS.md) | Screens and user flows for the MVP |
| [docs/CURSOR-RULES.md](docs/CURSOR-RULES.md) | Rules also live in [`.cursorrules`](.cursorrules) |
| [CONTRACT-INTERFACE.md](CONTRACT-INTERFACE.md) | Contract specs |

## Agent UI skills
Pinned UI / frontend agent skill stack for Cursor and other agents:

- Manifest: [`.agents/skills/ui-skills-export/SKILL.md`](.agents/skills/ui-skills-export/SKILL.md)
- Install or refresh (core): `./scripts/install-ui-skills.sh`
- Install motion / link-list stack: `./scripts/install-ui-skills-from-links.sh`
- Agent context: [`AGENTS.md`](AGENTS.md) · bookmarks: [`docs/design-bookmarks.md`](docs/design-bookmarks.md)
- Restore from lockfile: `npx skills experimental_install -a cursor -y --frozen-lockfile`

Cloud Agents run the lockfile restore via [`.cursor/environment.json`](.cursor/environment.json).
