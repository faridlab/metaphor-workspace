# Metaphor Consumer Workspace

> Type: **consumer workspace** — a product repo that *uses* Metaphor. Upstream framework crates / modules are declared in `metaphor.yaml` (`remote:` + `ref:`), resolved to SHAs in `metaphor.lock`, synced into `modules/` by `metaphor sync`. Apps live under `apps/`.
> This file orients Claude; depth lives in referenced docs — load on demand.

## Golden path

```bash
metaphor doctor                  # tooling + upstream health
scripts/install-hooks.sh         # once per clone: switch on the git hooks (commit-guard, env contract)
metaphor sync                    # clone/update remote modules to pinned refs
metaphor info                    # where am I?
metaphor migration run-all       # bring DBs up to date
metaphor dev serve               # run the current app
```

## Rules

- **MUST** run `metaphor sync` after pulling changes that touch `metaphor.yaml` or `metaphor.lock`.
- **MUST** treat `modules/` as read-only upstream clones — **NEVER** edit inside `modules/*` (wiped on next sync). Fix upstream, re-pin, re-sync.
- **MUST** pin refs in `metaphor.yaml`; check in `metaphor.lock`; **NEVER** hand-edit the lock — regenerate via `metaphor sync --update` and commit both together.
- **MUST** declare every hand-written, non-schema-derived file under `apps/<app>/metaphor.codegen.yaml` → `user_owned:`, and put hand code that extends a generated file in a `<name>.ext.rs` beside it, never inside the generated file (the `// <<< CUSTOM … // END CUSTOM` markers are retired: [ADR-0031](https://github.com/faridlab/metaphora/blob/main/docs/handbook/adr/0031-hand-code-lives-in-extension-files.md)). Unlisted changes are silently wiped by `metaphor schema generate --force`.
- **NEVER** copy files between apps — promote shared code to an upstream module.
- **MUST** declare every required runtime env var in the matching `.env.*.example` template (the example is the contract; stacks fail-fast on missing vars — no silent defaults).
- **MUST** use `{$VAR}` parse-time placeholders for Caddy site addresses, never `{env.VAR}`.
- **SHOULD** use `metaphor dev` / `metaphor test` / `metaphor build` over raw `cargo` / `gradle`.
- **MUST** run the chaos gate after business-flow-level changes (new/changed flow, cross-module seam, new external dependency, tenancy/RLS/auth, runtime infra) — see [`docs/chaos/README.md`](docs/chaos/README.md). Typos, cosmetics, docs-only, tests-only, and behavior-identical refactors are exempt.
- **MUST** read the target repo's own `CLAUDE.md` before working in any repo (each app, each module clone, sibling repos). The more-local `CLAUDE.md` always wins; don't carry assumptions across repo boundaries. Protocol: [`docs/agent/cross-repo.md`](docs/agent/cross-repo.md).

## AI consistency

Agents here work in parallel, each knowing only what it is given. Every rule that can be checked is a command
or a check that fails; only judgment is left to review. The full list, one line per rule, is
[`docs/agent/rules.md`](docs/agent/rules.md). The short form, with what enforces each rule:

| Rule | Enforced by |
|---|---|
| **MUST** start new hand-written code from the scaffold: `metaphor make <cmd>` run from the crate root, then the steps it prints, never a blank or hand-copied file; load the `code-patterns` skill first and name the command in every agent brief | `metaphor make check` on files a branch adds; the templates' conformance tests; review |
| **NEVER** edit inside `modules/*` (synced clones, wiped on the next `metaphor sync`) | `scripts/claude-hooks/guard.sh` |
| **NEVER** edit a generated file: hand code goes in a `<name>.ext.rs` beside it or a folder declared under `user_owned:` in `metaphor.codegen.yaml` | `guard.sh`; `metaphor schema doctor` in the app's pre-push hook |
| **MUST** declare behavior as a spec first (`schema/hooks/`, `schema/workflows/`, each rule with a stable error code and an `enforced_by:` pointer); code and spec must not drift | `metaphor rust baseline` (counts only fall); review |
| **MUST** declare every required runtime env var in the matching `.env.*.example`: the example is the contract | `metaphor env contract` (pre-push hook) |
| **MUST** keep commit messages and comments plain and self-contained: no planning shorthand, no AI attribution | `metaphor commit-guard` (commit-msg and pre-push hooks) |
| **SHOULD** track every unit of work: started before the first edit, in review while a gate is pending, done only with evidence (`metaphor brief '#N'`, `metaphor checkpoint`, `metaphor done '#N'`; they read a tracker, for example a DIT workspace named in `CLAUDE.local.md`) | `metaphor done`; review |
| **MUST** run the chaos gate after business-flow-level changes ([`docs/chaos/README.md`](docs/chaos/README.md)) | review; `metaphor chaos` |
| **MUST** add one line to [`docs/risk-register.md`](docs/risk-register.md) for a change that touches money, auth or permissions, order or payment state, data erasure or privacy, or a contract other modules use | `metaphor done` |
| **MUST** link [`docs/agent/rules.md`](docs/agent/rules.md) in every brief for an agent that writes or reviews code, and report departures from it in review format | `metaphor brief` (it cuts the page into the brief); review |
| **MUST** read the target repo's own `CLAUDE.md` before working in it; the more local one wins | `guard.sh` refuses edits in the folders listed in `scripts/claude-hooks/protected-paths.txt`; review |

Set up once per clone: `scripts/install-hooks.sh` (it runs `git config core.hooksPath .githooks`; `metaphor init`
runs `git init` but does not set it, and `metaphor hooks check` reports a repo that does not run its hooks). The
guard hook is wired in `.claude/settings.json` and needs a Claude Code restart to load; see
[`scripts/claude-hooks/README.md`](scripts/claude-hooks/README.md).

## Workspace shape

```
metaphor.yaml / metaphor.lock   # projects[] + resolved SHAs (check in together)
modules/                        # upstream clones — READ-ONLY (gitignored, rebuilt by sync)
apps/                           # __project__-service · __project__-webapp-* · __project__-mobile-provider
deployment/                     # compose.dev.yaml / compose.yaml, caddy/, observability, backups, chaos/ (fault kit)
docs/                           # runbooks + agent/ (dev playbook, rules.md) + chaos/ (resilience gate) + risk-register.md
scripts/                        # claude-hooks/ (guard hook for Claude Code), install-hooks.sh
.githooks/ · .claude/settings.json   # commit-msg, pre-push · the guard hook's wiring
metaphor.deploy.yaml            # envs (dev/uat/prod), services, image tags
```

## Load on demand — read before the matching task

| Read | Before |
|---|---|
| [`docs/agent/rules.md`](docs/agent/rules.md) | writing, reviewing or briefing any code change: every rule on one page, each with what enforces it; every agent brief links it |
| [`docs/risk-register.md`](docs/risk-register.md) | a change to money, auth, permissions, order or payment state, data erasure, privacy or a shared contract |
| [`docs/agent/per-app.md`](docs/agent/per-app.md) | touching any app (types, stacks, ports, quirks) |
| [`docs/agent/tasks.md`](docs/agent/tasks.md) | common tasks (update upstream, add app, migrations, deploy) |
| [`docs/agent/anti-patterns.md`](docs/agent/anti-patterns.md) | writing code/config — the full list with consequences |
| [`docs/agent/cross-repo.md`](docs/agent/cross-repo.md) | crossing into the framework tree or sibling product repos |
| [`docs/chaos/README.md`](docs/chaos/README.md) | the chaos gate: criteria, catalog, how to run |
| [`docs/LOCAL-DEVELOPMENT.md`](docs/LOCAL-DEVELOPMENT.md) · [`docs/PRODUCTION-DEPLOYMENT.md`](docs/PRODUCTION-DEPLOYMENT.md) · [`docs/RELEASE-RUNBOOK.md`](docs/RELEASE-RUNBOOK.md) | running stacks / shipping |
| `metaphor.deploy.yaml`, `deployment/compose.*.yaml` | deploy / stack work |
| Skill `metaphor-cli-master` · `backbone-cli-master` · `modules-orchestrator` | CLI depth, Backbone workflows, module composition |
