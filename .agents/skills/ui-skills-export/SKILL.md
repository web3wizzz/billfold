---
name: ui-skills-export
description: "Complete export package of all UI/frontend agent skills and installation commands (npx skills add + custom local skills). Use when setting up a new agent environment or exporting the full distinctive-UI stack to another Grok, Cursor, or agent."
type: reference
lifecycle: active
---

# UI / Frontend Skills Installation Export

Aggregates agent skills and install commands for building high-quality, non-generic frontends (including Billfold’s web3 wallet UI). Use this when bootstrapping a new agent environment or copying the stack to another Grok, Cursor, or cloud agent.

## Quick start (this repo)

```bash
# Restore pinned skills from skills-lock.json (CI / Cloud Agents)
npx skills experimental_install -a cursor -y --frozen-lockfile

# Or run the full install script (refreshes lock + skills)
./scripts/install-ui-skills.sh
```

Project skills live under `.agents/skills/`. Cursor loads `.agents/skills`, `.cursor/skills`, and global `~/.cursor/skills`.

## Global / CLI skills (`npx skills add`)

Requires Node.js 22.20+ and the [`skills` CLI](https://skills.sh/docs/cli). For **user-wide** installs add `-g`; for **this repo** omit `-g`. Always pass `-a cursor -y` in scripts and Cloud Agent `install` hooks.

### Core frontend and design

```bash
npx skills add anthropics/skills --skill frontend-design -a cursor -y
npx skills add nextlevelbuilder/ui-ux-pro-max-skill --skill ui-ux-pro-max -a cursor -y
npx skills add Leonxlnx/taste-skill --skill design-taste-frontend -a cursor -y
npx skills add wshobson/agents --skill design-system-patterns -a cursor -y
npx skills add wshobson/agents --skill tailwind-design-system -a cursor -y
```

| Skill | Role |
| --- | --- |
| `frontend-design` | Distinct visual direction, typography, anti-template aesthetics |
| `ui-ux-pro-max` | Searchable UI/UX intelligence (styles, palettes, fonts, a11y, stacks) |
| `design-taste-frontend` | Anti-slop marketing/site builder with browser QA gates |
| `design-system-patterns` | Component libraries and design-system architecture |
| `tailwind-design-system` | Tailwind v4 tokens, component libraries, responsive patterns |

### React / Next.js

```bash
npx skills add vercel-labs/agent-skills --skill vercel-react-best-practices -a cursor -y
npx skills add wshobson/agents --skill nextjs-app-router-patterns -a cursor -y
npx skills add wshobson/agents --skill react-state-management -a cursor -y
```

**Note:** Vercel renamed `react-best-practices` to **`vercel-react-best-practices`** in `vercel-labs/agent-skills`.

### Review, accessibility, and browser tooling

```bash
npx skills add vercel-labs/agent-skills --skill web-design-guidelines -a cursor -y
npx skills add vercel-labs/agent-browser --skill agent-browser -a cursor -y
```

| Skill | Role |
| --- | --- |
| `web-design-guidelines` | UI/a11y/UX review against web interface guidelines |
| `agent-browser` | Playwright-style browser automation for QA and dogfooding |

### Global-only one-liner block (copy to another machine)

Append `-g` to each command above when installing to `~/` scope instead of the project.

### From social / resource links (Scrolltide, Arc, Krutik, 21st, motion libs)

One shot:

```bash
./scripts/install-ui-skills-from-links.sh
```

| Source site | Install | Skill / tool |
| --- | --- | --- |
| [scrolltide.co](https://scrolltide.co) | `npx skills add scrolltide/ai-studio-skill --skill scrolltide-ai-studio -a cursor -y` | Scroll-driven sites + prompt export |
| [uiarc.dev](https://uiarc.dev) | `npx shadcn@latest add https://uiarc.dev/r/arc-skill.json` + MCP `https://uiarc.dev/api/mcp` | `arc` skill folder |
| [ui.krutikraut.com](https://ui.krutikraut.com) | `npx skills add krutikkkkkkkkk/creative-ui --skill classical-collage-web-design` (+ `lasting-logo-design`) | MCP `https://ui.krutikraut.com/mcp` |
| [magicui.design](https://magicui.design) | `npx skills add magicuidesign/magicui --skill magic-ui -a cursor -y` | Landing motion components |
| [ui.aceternity.com](https://ui.aceternity.com) | `npx skills add secondsky/claude-skills --skill aceternity-ui -a cursor -y` | Aceternity patterns |
| [21st.dev](https://21st.dev) | `npx skills add 21st-dev/skill --skill 21st-cli-use` (+ `21st-ui-build`, `21st-registry`) | Catalog CLI |
| [shoogle.dev](https://shoogle.dev) / registries | `npx skills add mattbx/shadcn-skills --skill shadcn-component-discovery -a cursor -y` | Find shadcn items |
| [threejs.org](https://threejs.org) | `npx skills add cloudai-x/threejs-skills --skill threejs-fundamentals` (+ shaders, animation) | 3D heroes |
| Motion roundup | `npx skills add freshtechbro/claudedesignskills --skill animated-component-libraries -a cursor -y` | Multi-library motion |
| Inspiration lists | `npx skills add vanessaliu036-lab/marketingskills --skill web-design-reference -a cursor -y` | Bookmark-style refs |

**Not installable as skills** (bookmark only): jitter.video, lottielab, svgator, awwwards, godly, land-book, fontshare, raindrop, masko.ai, etc. See `docs/design-bookmarks.md`.

## Cursor plugins (not installed via `npx skills`)

Enable these in **Cursor → Settings → Plugins** (or your team plugin marketplace). They ship additional skills under the plugin cache:

| Plugin / bundle | Skill(s) | When to use |
| --- | --- | --- |
| **shadcn** | `shadcn` | shadcn/ui components, registries, project fixes |
| **cursor-public (superpowers)** | `brainstorming`, `modern-web-guidance`, TDD/debugging workflows | Modern CSS/API guidance; creative UI planning |
| **Figma** | `figma-use`, `figma-design-to-code`, motion/shaders/spec skills | Design ↔ code when Figma is source of truth |
| **Remotion** | `remotion-*` | Motion graphics and video UI, not static wallet chrome |
| **Chrome extensions** | `chrome-extensions` | If Billfold ships a browser extension |

## Cloud Agent `environment.json`

Add to `.cursor/environment.json` so agents restore skills on boot:

```json
{
  "install": "npx skills experimental_install -a cursor -y --frozen-lockfile"
}
```

Commit `skills-lock.json` with the repo. Update skills with `./scripts/install-ui-skills.sh` and commit the changed lockfile.

## When to invoke which skill

1. **New screen or visual refresh** → `frontend-design` + `design-taste-frontend` (or `ui-ux-pro-max` for data-driven palettes).
2. **Scroll marketing / cinematic hero** → `scrolltide-ai-studio` + `threejs-fundamentals` + `frontend-animation-patterns`.
3. **shadcn drop-in UI** → `arc`, `aceternity-ui`, `magic-ui`, `21st-cli-use`, `shadcn-component-discovery`.
4. **Editorial / classical collage look** → `classical-collage-web-design` (Krutik registry + MCP).
5. **Component library / tokens** → `tailwind-design-system` + `design-system-patterns` + plugin `shadcn`.
6. **Next.js wallet app routes** → `nextjs-app-router-patterns` + `vercel-react-best-practices`.
7. **Wallet state (accounts, balances, tx)** → `react-state-management`.
8. **Before shipping UI** → `web-design-guidelines` + `walkthrough-artifacts` (Cursor built-in) for proof.
9. **E2E or visual QA** → `agent-browser`.

## Maintenance

```bash
npx skills list              # project skills
npx skills update -y         # bump to latest upstream
npx skills add <repo> --list # discover skill names before pinning
```

Security: review [skills.sh](https://skills.sh/) risk ratings after install; `design-taste-frontend` may flag higher risk because it drives real browser automation.