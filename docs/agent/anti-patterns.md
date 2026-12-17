# Anti-patterns — the long list

Each entry states the mistake and its consequence once. Rules already in the
workspace `CLAUDE.md` (modules read-only, lock discipline, no copying between
apps, Caddy `{$VAR}`, env example contract) are not repeated here.

## Upstream / modules

- **Running `cargo build` inside `modules/*`** — pollutes the upstream
  working tree. Use `metaphor build` (builds in the right place).

## Codegen safety

- **Adding a hand-written file inside a generator-owned tree**
  (`src/application/service/`, `src/domain/entity/`, `migrations/`, …)
  without listing it under `user_owned:` in `metaphor.codegen.yaml` — the
  next `metaphor schema generate --force` silently deletes it.
- **Hand-editing a generator-emitted file** — regeneration writes it whole
  and `metaphor schema doctor` fails on the drift. Put hand code in a
  `<name>.ext.rs` file beside it (ADR-0031), or list a wholly hand-written
  file under `user_owned:`. Enforced by: `scripts/claude-hooks/guard.sh`
  (Claude Code hook) and `metaphor schema doctor`.
- **A hand-maintained migration that still carries the generator header** —
  it gets swept by `--force`. Remove the marker, move it to the manual
  migrations dir, or pin its path under `user_owned:`.
- **Starting hand-written Rust from a blank or hand-copied file** — every
  agent then writes the same thing a different way. Start from `metaphor make`
  ([`rules.md`](rules.md) §1). Enforced by: `metaphor make check`.

## Environments / compose

- **Running the dev and prod compose files simultaneously** — both bind
  `127.0.0.1:5432` and collide. Pick one.
- **Hand-editing `.env.prod` on the VPS without updating `.env.prod.example`
  in git** — the example is the contract; required vars are enforced at
  startup.
- **Deleting the cargo volumes while a dev container runs** — a long cold
  rebuild. Chaos experiments may only stop/start/recreate services, never
  volumes.
- **Running host and container Vite for the same webapp** — they fight over
  the dev-server port.

## Probing / testing

- **Probing `http://localhost:<port>`** — on many macOS hosts `localhost`
  resolves to `::1` first while the stack binds `127.0.0.1` only, and
  probes skip-false-pass. Always use the explicit `127.0.0.1` address.
- **Trusting a piped command's exit code** (`cargo test | tail` reports
  tail's status) — redirect to a file and read the real `$?`, or use
  PIPESTATUS.
- **Running stateful test harnesses concurrently** — shared fixtures sweep
  each other's state. Serialize them.

## Docs / process

- **Merging a change to money, auth, privacy or a shared contract without a
  register line** — nobody re-proves it later. Add one line to
  [`../risk-register.md`](../risk-register.md). Enforced by: `metaphor done`.
- **Skipping a git hook** (`--no-verify`) or never switching them on — the
  commit guard and env contract never run. `scripts/install-hooks.sh` once per
  clone; `metaphor hooks check` reports a repo that does not run its hooks.
- **Session jargon in commit messages, code comments, or docs** ("sprint 3",
  "ticket-42 done", pass/matrix counts) — write generic, self-contained
  language a reader next year still understands. Enforced by:
  `metaphor commit-guard` (commit-msg and pre-push hooks).
- **`source <(cmd)` in dev scripts on stock macOS bash 3.2** — silently
  delivers nothing. Use `eval "$(cmd | sed 's/^/export /')"`.
