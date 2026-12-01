#!/usr/bin/env bash
# Install or refresh the Billfold UI/frontend agent skill stack for Cursor.
# Pins versions in skills-lock.json at the repo root.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

AGENT_ARGS=(-a cursor -y)
GLOBAL="${SKILLS_GLOBAL:-0}"

if [[ "$GLOBAL" == "1" ]]; then
  AGENT_ARGS=(-g "${AGENT_ARGS[@]}")
fi

install() {
  local repo="$1"
  local skill="$2"
  echo "→ $repo ($skill)"
  npx skills add "$repo" --skill "$skill" "${AGENT_ARGS[@]}"
}

# Core frontend & design
install anthropics/skills frontend-design
install nextlevelbuilder/ui-ux-pro-max-skill ui-ux-pro-max
install Leonxlnx/taste-skill design-taste-frontend
install wshobson/agents design-system-patterns
install wshobson/agents tailwind-design-system

# React / Next.js
install vercel-labs/agent-skills vercel-react-best-practices
install wshobson/agents nextjs-app-router-patterns
install wshobson/agents react-state-management

# Review & browser
install vercel-labs/agent-skills web-design-guidelines
install vercel-labs/agent-browser agent-browser

echo ""
npx skills list
echo "Done. Commit skills-lock.json and .agents/skills/ if changed."