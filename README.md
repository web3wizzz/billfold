# billfold

A web3 wallet.

## Agent UI skills

This repo ships a pinned **UI / frontend agent skill stack** for Cursor and other agents:

- Manifest: [`.agents/skills/ui-skills-export/SKILL.md`](.agents/skills/ui-skills-export/SKILL.md)
- Install or refresh (core): `./scripts/install-ui-skills.sh`
- Install motion / link-list stack: `./scripts/install-ui-skills-from-links.sh`
- Agent context: [`AGENTS.md`](AGENTS.md) · bookmarks: [`docs/design-bookmarks.md`](docs/design-bookmarks.md)
- Restore from lockfile: `npx skills experimental_install -a cursor -y --frozen-lockfile`

Cloud Agents run the lockfile restore via [`.cursor/environment.json`](.cursor/environment.json).
