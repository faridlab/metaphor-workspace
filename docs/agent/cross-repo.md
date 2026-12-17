# Cross-repo protocol

Products built on Metaphor span several repos in one session: this
workspace, the framework tree, individual module repos, sibling product
workspaces. This protocol prevents the two classic cross-repo failures:
editing a repo by the wrong repo's rules, and carrying assumptions across
boundaries.

## The law

The workspace `CLAUDE.md` states it: read the target repo's `CLAUDE.md`
first, the more local one wins (workspace < app < module), verify ports,
commands and env contracts in the target repo, never edit `modules/*`.
The Claude Code guard hook (`scripts/claude-hooks/guard.sh`) refuses edits in
`modules/*` and in any folder listed in `scripts/claude-hooks/protected-paths.txt`,
where sibling products and client repos belong.

## Typical targets

| Repo | Role |
|---|---|
| This workspace | the product: apps, deployment, docs |
| Framework repos (`metaphor-cli`, plugin crates) | the `metaphor` CLI and its plugins |
| `backbone-*` module repos | upstream domain modules, pinned by tag |
| Framework crates (`backbone-framework`, …) | the runtime crates services compose |
| Sibling product workspaces | other products on the same framework — same family, different rules |

## When you change upstream

A framework/module fix rides the release train: commit upstream → tag →
bump the pin in this workspace's `metaphor.yaml` → `metaphor sync --update`
→ commit `metaphor.yaml` + `metaphor.lock` together.

The metaphor-agent skill pack is embedded at compile time: after editing
pack assets upstream, rebuild and reinstall the agent binary before
`metaphor agent install` carries the changes into repos.
