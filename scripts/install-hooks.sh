#!/usr/bin/env bash
# Switch on the versioned git hooks of the workspace and of every app repo under apps/ that ships a
# .githooks folder. Run once per clone; every worktree of a repo shares the setting.
# (`metaphor init` runs `git init` but does not set core.hooksPath, so this step is yours.)
#
# The commit-msg and pre-push hooks run `metaphor commit-guard` (metaphor 0.8.0 or later); installing
# the hooks does not install metaphor. `metaphor hooks check` reports a repo that does not run its hooks.
set -euo pipefail

workspace="$(cd "$(dirname "$0")/.." && pwd)"

enable() { # enable <repo folder>
  git -C "$1" config core.hooksPath .githooks
  echo "install-hooks: $(basename "$1"): core.hooksPath = .githooks"
}

enable "$workspace"
for app in "$workspace"/apps/*/; do
  [ -d "$app" ] || continue
  if [ -e "${app}.git" ] && [ -d "${app}.githooks" ]; then
    enable "${app%/}"
  fi
done
