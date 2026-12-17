# The rules, on one page

Every brief for an agent that writes or reviews code in this workspace links this page and says
"follow `docs/agent/rules.md`". It is short on purpose: each line points to the place that holds the
detail, and says what enforces it. A rule marked **review** has no check yet; the reviewer, and the
agent's own report, must look for it by hand. A rule whose check lives in an app is enforced once that
app turns the check on; until then it is **review** too.

Read first: the workspace `CLAUDE.md` (its "AI consistency" section lists the same rules by tool), then the
target repo's own `CLAUDE.md` (the more local one wins on conflict), then this page.

## 1. Start from the scaffold, never from a blank file

| Writing | Start from | Enforced by |
|---|---|---|
| Rust: flow, value object, refusal, hook rule, ext, migration, consumer, aggregate, handler, repository, service, event, command, query | `metaphor make <cmd>` run from the crate root, then the steps it prints; load the `code-patterns` skill; compare the result with the pattern page of that kind | the templates' conformance test; `metaphor make check` on every file a branch adds (a file must carry its template's marks or say `// scaffold-departure: <why>` at the top); review for the rest |
| A new entity | `schema/models/<entity>.model.yaml`, then `metaphor schema generate` | `metaphor schema doctor` (an app's schema guard, run from its pre-push hook) |
| A screen, a client area or any code an app's own scaffold covers (a `make:area`-style package script named in the app's `CLAUDE.md`) | that scaffold, then its worked example | the scaffold's own `--check`; review |
| Generic code two apps need | an upstream module, never a copy between apps | review; a rule check for exact copies where an app has one |

Old files are never judged by these checks: only files a branch adds. A departure from the scaffold or a pattern
page is reported in review format (stable `F1` ids, `file:line`, the rule broken). It stays only with the owner's
OK, recorded next to the code.

## 2. Architecture

| Rule | Enforced by |
|---|---|
| The twelve Rust rules NS01 to NS12 ([metaphora handbook](https://github.com/faridlab/metaphora/blob/main/docs/handbook/rust-rules.md)): typed errors, no panic on input, designed ownership, pure core, comments say why | clippy pedantic, `cargo deny`, `metaphor rust boundary` and `metaphor rust inline-tests` where an app runs them; review |
| Domain and application code never touch the database driver, the HTTP framework, the network, `std::env` or the wall clock; the edge passes them in (NS06) | `metaphor rust boundary` |
| Hand code only in `*.ext.rs` or a folder declared under `user_owned:` in `metaphor.codegen.yaml`; never edit a generated file | `scripts/claude-hooks/guard.sh` (Claude Code); `metaphor schema doctor` in the app's pre-push hook |
| Behaviour is declared before code: write-path rules and state machines in the app's `schema/hooks/`, multi-step flows in `schema/workflows/`, each rule with a stable error code and an `enforced_by:` pointer; a behaviour change updates its spec | `metaphor rust baseline` (the rule counts may only fall); review for drift |
| One owner per state machine and money rule: a state's words, a price sum or a refund rule is written once and imported | review |
| Money is integer minor units; ids and states are types, not strings | review; clippy and the type system for the rest |
| No file copied between apps: promote shared code to an upstream module | review |

## 3. Size and style

| Rule | Enforced by |
|---|---|
| A Rust file under ~300 lines (split above 500), a function under ~50 | `metaphor rust boundary` ratchet for files; clippy `too_many_lines`; review |
| Comments say why, in plain words; no planning shorthand (wave or pass labels, spec ids, matrix counts) in comments or commit messages; no AI attribution lines | `metaphor commit-guard` (commit-msg and pre-push hooks, `.githooks/`) |
| No swallowed failure without a stated reason | clippy ratchet; `metaphor rust boundary`; review in other languages |
| English identifiers with the business word; a file is named after its main thing | review |

## 4. Safety: what an agent never does

- Never edit `modules/` (synced clones, wiped on the next `metaphor sync`), a generated file, another repo
  listed in `scripts/claude-hooks/protected-paths.txt`, or someone else's uncommitted work. Enforced by:
  `scripts/claude-hooks/guard.sh`.
- Never read, print or copy a secret env file (`.env`, `.env.*` that is not `*.example`). Read the `*.example`
  for names. Enforced by: `guard.sh` for the file tools and the common shell readers; review for the rest.
- Never hand-edit `metaphor.lock`, and never add a module `ref:` where `refs_from` derives it. Upgrade by the
  documented route, then `metaphor sync`.
- Never force-push, rewrite pushed history, skip a hook (`--no-verify`) or delete a tag. If a hook or a
  permission refuses, stop and report it.
- Never run destructive container commands (`volume prune`, `down -v`) on a stack you did not start.
- Never restart or stop the dev servers other people use; use your own ports.
- Every required runtime variable is declared in the matching `.env.*.example`: the example is the contract.
  Enforced by: `metaphor env contract` (pre-push hook).

## 5. How a change is done

1. Its own git worktree and branch; no merge and no push to the main branch. The coordinator merges.
2. Track it: when the workspace has a tracker, the issue is `in_progress` before the first edit, `review`
   while a gate is pending, `done` only with evidence. `metaphor brief '#N'` writes the one page to read
   first, `metaphor checkpoint` keeps a long task resumable, and `metaphor done '#N'` lists what is missing
   before anyone says "done". Without a tracker, the branch and its report carry the same facts.
3. Checks per change: typecheck, lint, the tests of the changed code and of its direct users (found with the
   code graph, never a whole folder). A migration runs its own test both ways. Full suites run once a week.
4. A user-facing change gets screenshots of the changed screen at phone and desktop width.
5. Money, auth or permissions, order or payment state, data erasure or privacy, or a contract other modules
   use: one line in [`../risk-register.md`](../risk-register.md) naming the proof. Enforced by:
   `metaphor done` (it looks for the line).
6. A business-flow change (new or changed flow, cross-module seam, new external dependency, tenancy or auth,
   runtime infrastructure) runs the chaos gate ([`../chaos/README.md`](../chaos/README.md)).
7. Stage by explicit file list; plain, self-contained commit messages with no attribution lines.
8. Clean up: worktrees (after checking nothing is uncommitted), branches, servers, throwaway stacks and
   databases. Never delete what someone else may still be working in.

## 6. The report

Branches and commits per repo; what changed; the checks run, with counts and why those dependent tests;
screenshots; risk-register lines; every departure from this page in review format; anything left undone and
why.
