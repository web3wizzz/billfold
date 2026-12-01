#!/usr/bin/env bash
# Skills with explicit install commands from uiarc.dev, scrolltide.co, ui.krutikraut.com,
# magicui, aceternity, 21st.dev, and related X/thread resource lists.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

AGENT_ARGS=(-a cursor -y)
GLOBAL="${SKILLS_GLOBAL:-0}"
[[ "$GLOBAL" == "1" ]] && AGENT_ARGS=(-g "${AGENT_ARGS[@]}")

install() {
  echo "→ $1 ($2)"
  npx skills add "$1" --skill "$2" "${AGENT_ARGS[@]}"
}

# Scrolltide
install scrolltide/ai-studio-skill scrolltide-ai-studio

# Krutik creative-ui (ui.krutikraut.com)
install krutikkkkkkkkk/creative-ui classical-collage-web-design
install krutikkkkkkkkk/creative-ui lasting-logo-design

# Animation component libraries
install magicuidesign/magicui magic-ui
install secondsky/claude-skills aceternity-ui
install freshtechbro/claudedesignskills animated-component-libraries
install domedad/frontend-animation-patterns frontend-animation-patterns

# 21st.dev
install 21st-dev/skill 21st-cli-use
install 21st-dev/skill 21st-registry
install 21st-dev/skill 21st-ui-build

# Registries + Three.js + inspiration skill
install mattbx/shadcn-skills shadcn-component-discovery
install cloudai-x/threejs-skills threejs-fundamentals
install cloudai-x/threejs-skills threejs-shaders
install cloudai-x/threejs-skills threejs-animation
install vanessaliu036-lab/marketingskills web-design-reference

# Arc UI (shadcn skill bundle — lands in .claude/skills/arc)
echo "→ uiarc (arc skill via shadcn)"
npx shadcn@latest add https://uiarc.dev/r/arc-skill.json -y -o
if [[ -d .claude/skills/arc ]]; then
  mkdir -p .agents/skills
  rm -rf .agents/skills/arc
  cp -r .claude/skills/arc .agents/skills/arc
fi

npx skills list
echo "Done. Commit skills-lock.json, .agents/skills/, and .claude/skills/arc if changed."