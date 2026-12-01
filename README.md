# billfold

A web3 wallet.

## Agent UI skills

This repo ships a pinned **UI / frontend agent skill stack** for Cursor and other agents:

- Manifest: [`.agents/skills/ui-skills-export/SKILL.md`](.agents/skills/ui-skills-export/SKILL.md)
- Install or refresh: `./scripts/install-ui-skills.sh`
- Restore from lockfile: `npx skills experimental_install -a cursor -y --frozen-lockfile`

Cloud Agents run the lockfile restore via [`.cursor/environment.json`](.cursor/environment.json).
