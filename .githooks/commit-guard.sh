# shellcheck shell=sh
# Sourced by the commit-msg and pre-push hooks: runs the shared commit-guard checker.
#
# The checker is `metaphor commit-guard` (metaphor 0.8.0 and later). It refuses planning shorthand
# (wave or pass labels, spec ids, matrix counts) and AI attribution lines in a commit message and in
# the comments a push adds.
#
# When metaphor is missing, or too old to have `commit-guard`, the hook says so and lets the commit
# or push through, so a machine that is only being set up is not locked out. Set
# METAPHOR_HOOKS_STRICT=1 (in CI, or on a machine where agents commit) to refuse instead.

# The page every fix points at.
COMMIT_GUARD_SEE="docs/agent/rules.md"

# run_commit_guard <mode> [args...]: runs the checker; stdin passes through (pre-push).
run_commit_guard() {
  if command -v metaphor >/dev/null 2>&1 && metaphor commit-guard --help >/dev/null 2>&1; then
    metaphor commit-guard --see "$COMMIT_GUARD_SEE" "$@"
    return $?
  fi
  echo "commit-guard: needs metaphor 0.8.0 or later" >&2
  echo "  fix: install or upgrade metaphor: curl -fsSL https://raw.githubusercontent.com/faridlab/metaphor-cli/main/install.sh | bash" >&2
  if [ "${METAPHOR_HOOKS_STRICT:-}" = 1 ]; then
    echo "  METAPHOR_HOOKS_STRICT=1 is set, so the commit or push is refused" >&2
    return 1
  fi
  echo "  this check is skipped for now" >&2
  return 0
}
