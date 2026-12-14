#!/usr/bin/env bash
# Tracked entry point for local validation of kinoite-bluebuild.
#
# Why this file exists: `.agents/` stays local-only by policy (see
# .gitignore/.aiignore), so a fresh clone has no auditor. This script is the
# stable, always-present command:
#
#   ./scripts/validate.sh            # summary (default: only [FAIL]/[WARN])
#   ./scripts/validate.sh --summary  # explicit summary (same as default)
#   ./scripts/validate.sh --verbose  # full audit (or VALIDATE_VERBOSE=1)
#
# Behaviour:
#   1. If the local validator (.agents/skills/kinoite-audit-clean/scripts/
#      audit-repo-and-host.sh) is present, exec it with the same arguments:
#      it stays the SSOT and adds sections [4/5] (read-only host baseline)
#      and [5/5] (unit-reference checks).
#   2. Otherwise (clean clone) run the tracked embedded audit, which sources
#      the same check module the local validator uses
#      (scripts/lib/audit-checks.sh, sections [1/5]-[3/5]): YAML/JSON/TOML/XML
#      and shell syntax, base-image pin guard, from-file/files/dnf reference
#      resolution, cross-domain overlay collisions, podman greeter guards,
#      NVIDIA kargs, BlueBuild CLI version SSOT and PROJECTS.md coverage.
#
# No image is built and nothing is pushed. Mandatory tools (git,
# python3+PyYAML, systemd-analyze, bluebuild) missing => hard failure with an
# explicit [FAIL], never a silent skip; udevadm/visudo are [WARN]-only.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

LOCAL_AUDIT="$ROOT_DIR/.agents/skills/kinoite-audit-clean/scripts/audit-repo-and-host.sh"

# Default is summary (token-efficient); full output only on request:
#   VALIDATE_VERBOSE=1 ./scripts/validate.sh   or   ./scripts/validate.sh --verbose
VALIDATE_VERBOSE="${VALIDATE_VERBOSE:-0}"
if [[ $# -eq 0 && "$VALIDATE_VERBOSE" != "1" ]]; then
    set -- --summary
elif [[ $# -eq 1 && "$1" == "--verbose" ]]; then
    VALIDATE_VERBOSE=1
    set --
elif [[ $# -eq 1 && "$1" == "--summary" ]]; then
    :
elif [[ $# -gt 0 ]]; then
    echo "error: unknown argument(s): $* (only --summary/--verbose are supported)" >&2
    echo "usage: $0 [--summary|--verbose]" >&2
    exit 2
fi

if [[ -x "$LOCAL_AUDIT" ]]; then
    exec "$LOCAL_AUDIT" "$@"
fi

SUMMARY_MODE=0
if [[ $# -eq 1 && "$1" == "--summary" ]]; then
    SUMMARY_MODE=1
fi

FAILURES=0
# shellcheck disable=SC2034  # consumed by scripts/lib/audit-checks.sh
MANDATORY_MISSING=""
# shellcheck disable=SC2034  # consumed by scripts/lib/audit-checks.sh
OPTIONAL_MISSING=""

fail() {
    echo "[FAIL] $*"
    FAILURES=$((FAILURES + 1))
}

# shellcheck source=lib/audit-checks.sh disable=SC1091
source "$ROOT_DIR/scripts/lib/audit-checks.sh"

if [[ "$SUMMARY_MODE" -eq 1 && -z "${_AUDIT_SUMMARY_BUFFERED:-}" ]]; then
    audit_summary_run "$0"
fi

echo "[INFO] Local validator not found at .agents/skills/kinoite-audit-clean/scripts/;"
echo "[INFO] running the tracked embedded audit (sections [1/5]-[3/5])."
echo "[INFO] Sections [4/5] host baseline and [5/5] unit-reference checks run only"
echo "[INFO] with the local validator present (they need the booted host view)."

audit_core_checks
audit_tool_status
audit_verdict
