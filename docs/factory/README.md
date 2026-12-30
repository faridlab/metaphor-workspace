# Run a DIT task with Factory

Use an existing Metaphor project and DIT workspace. Install the Factory CLI and authenticate the supported Codex and Claude Code CLIs using their usual login flows. Codex works in a dedicated Git worktree. Claude reviews the tested patch and handoff. The operator approves the same commit after the required checks pass.

## Prepare the local files

From the consumer workspace root, copy the examples into the ignored local state directory.

```sh
umask 077
mkdir -p .metaphor-factory
cp -n docs/factory/config.example.json .metaphor-factory/config.json
cp -n docs/factory/policy.example.json .metaphor-factory/policy.json
metaphor show projects
metaphor-factory --config .metaphor-factory/config.json check-config
```

The sample workspace is named `product`. It resolves projects through this workspace's `metaphor.yaml` and uses a local environment. For each run, set the allowed paths, a descriptive commit subject, and the required command arguments in the copied policy. The example runs locked Cargo tests from the selected app. Substitute the native build, lint, test or other required checks that your project uses.

When the approved environment has Orcargo, set its `orcargo.config` path relative to the workspace root and its `orcargo.environment` to the named target. In the policy gate operation, set `kind` to `orcargo`, `config` to the absolute path of that same file, and `target` to the same environment. Set `command` to `check` for readiness or `status` for health. Using the same absolute file lets Factory verify the target from the detached worktree.

## Execute and review

Set `PROJECT` to the name in `metaphor.yaml` and `PROJECT_DIR` to that project's checkout path. Set `DIT_WORKSPACE` and `ISSUE` to the existing tracker and numerical issue. The issue must be ready. Write `.metaphor-factory/task.md` with the approved scope, acceptance criteria and applicable rules from [the workspace guide](../agent/rules.md) and the app's own instructions.

```sh
config=.metaphor-factory/config.json
metaphor-factory --config "$config" resolve --workspace product --project "$PROJECT" --environment local
metaphor-factory --config "$config" run register --tracker "$DIT_WORKSPACE" --issue "$ISSUE"
```

Set `RUN` to the returned ID and use the approved base revision. The example reads the commit from the selected checkout. Run the checks in an isolated environment whenever the project needs services.

```sh
BASE=$(git -C "$PROJECT_DIR" rev-parse HEAD)
metaphor-factory --config "$config" run execute "$RUN" \
  --workspace product --project "$PROJECT" --environment local --base "$BASE" \
  --policy .metaphor-factory/policy.json --task .metaphor-factory/task.md
metaphor-factory --config "$config" run attempts "$RUN"
```

Check the handoff, revision, gate receipts and findings under `.metaphor-factory/state/artifacts`. If the current evidence is clean and you approve it, set `TESTED` to the tested revision returned by the run and `OPERATOR` to your operator name.

```sh
metaphor-factory --config "$config" run approve "$RUN" \
  --revision "$TESTED" --operator "$OPERATOR" --complete-issue
```

Use the project's regular integration and release process after approval.
