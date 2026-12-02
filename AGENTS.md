# Billfold — agent instructions

Web3 wallet project. UI work should look crafted, not template-generated.

## Setup

- Restore pinned agent skills: `npx skills experimental_install -a cursor -y --frozen-lockfile`
- Or full refresh: `./scripts/install-ui-skills.sh` and `./scripts/install-ui-skills-from-links.sh`

## UI skill routing

| Task | Skills |
| --- | --- |
| Scroll / cinematic marketing | `scrolltide-ai-studio`, `frontend-animation-patterns`, `threejs-*` |
| Landing polish (anti-AI-slop) | `design-taste-frontend`, `frontend-design`, `ui-ux-pro-max` |
| shadcn registries (Krutik, Arc, community) | `shadcn-component-discovery`, `arc` (`.claude/skills/arc` or MCP) |
| Aceternity / Magic UI motion | `aceternity-ui`, `magic-ui`, `animated-component-libraries` |
| 21st.dev components | `21st-cli-use`, `21st-ui-build`, `21st-registry` |
| Classical / editorial look | `classical-collage-web-design` |
| Wallet app (Next.js) | `nextjs-app-router-patterns`, `vercel-react-best-practices`, `react-state-management` |
| Review before ship | `web-design-guidelines`, `agent-browser` |

Full manifest: `.agents/skills/ui-skills-export/SKILL.md`

## MCP (optional, requires sign-in)

- Arc UI: `https://uiarc.dev/api/mcp`
- creative-ui (Krutik): `https://ui.krutikraut.com/mcp`

## shadcn registries

```json
{
  "registries": {
    "@uiarc": "https://uiarc.dev/r/{name}.json",
    "@creative-ui": "https://ui.krutikraut.com/r/{name}.json"
  }
}
```

Install Arc agent skill: `npx shadcn@latest add https://uiarc.dev/r/arc-skill.json`

## Design bookmarks

Inspiration-only URLs (no install): `docs/design-bookmarks.md`

## Controls

Never use native select, checkbox, or radio controls, or icon-less settings rows. Use lucide-react icons with styled components from the design system.
