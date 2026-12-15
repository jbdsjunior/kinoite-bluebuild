# shellcheck shell=bash
# Shared local-audit checks for kinoite-bluebuild: sections [1/5] to [3/5].
#
# Extracted verbatim (plus the base-image pin guard) from the local-only
# auditor so that BOTH validators run the exact same code, with no drift:
#
#   .agents/skills/kinoite-audit-clean/scripts/audit-repo-and-host.sh
#       local SSOT; sources this file and adds [4/5] host inspection and
#       [5/5] unit-reference checks.
#   scripts/validate.sh
#       tracked fallback for a clean clone without .agents/; sources this
#       file and stops after [3/5] (sections 4-5 need the host view).
#
# Caller contract (both callers source this file after `cd` to the repo root
# with `set -euo pipefail` and the following state initialized):
#   fail <msg>            prints "[FAIL] <msg>" and increments FAILURES
#   FAILURES=0
#   MANDATORY_MISSING=""
#   OPTIONAL_MISSING=""
#
# Tool classification is part of the contract (see docs/BUILDING.md "Local
# validation"): git, python3+PyYAML, systemd-analyze and the BlueBuild CLI
# are MANDATORY (absence is a hard failure, never a silent skip); udevadm
# and visudo are OPTIONAL (absence is a [WARN]).
#
# Sub-check map inside audit_core_checks() (line numbers at time of writing;
# re-grep 'echo "=== [' after edits that move blocks):
#   [1/5] syntax & permissions            L35
#   [2/5] parsed references (i)+(ii)      L168-169
#   [2/5] overlay collisions (iii)        L287
#   [2/5] podman greeter guards (iv)      L299
#   [2/5] NVIDIA kargs asserts (v)        L326
#   [3/5] PROJECTS.md coverage            L365

audit_core_checks() {
# Fundamental tools: without these no check below can run at all.
for tool in git python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[FAIL] Mandatory tool missing: $tool (required for local validation; install it and re-run)" >&2
        exit 1
    fi
done

echo "=== [1/5] Syntax & Permissions Validation ==="
while IFS= read -r file; do
    case "$file" in
        files/base/usr/bin/*|files/shell/etc/profile.d/*|.agents/skills/*/scripts/*.sh|scripts/*.sh)
            if ! bash -n "$file"; then
                fail "Shell syntax error in $file"
            fi
            ;;
    esac
    if [[ "$file" == */usr/bin/* || "$file" == */system-sleep/* || "$file" == .agents/skills/*/scripts/*.sh ]]; then
        if [[ ! -x "$file" ]]; then
            fail "Missing executable (+x) permission on $file"
        fi
    fi
    # Tracked entry points (scripts/*.sh) must be executable; the shared
    # module under scripts/lib/ is sourced only and stays non-executable.
    if [[ "$file" == scripts/*.sh && "$file" != scripts/lib/* && ! -x "$file" ]]; then
        fail "Missing executable (+x) permission on $file"
    fi
done < <(git ls-files)

if ! python3 - <<'PY'
import json, subprocess, sys, tomllib, xml.etree.ElementTree as ET

try:
    import yaml
except ImportError:
    # PyYAML is MANDATORY: YAML syntax validation must never degrade to a
    # silent skip. Exit non-zero so the caller records a failure.
    print("[FAIL] Mandatory tool missing: PyYAML (python3 module 'yaml'); "
          "YAML syntax validation cannot run. Install PyYAML and re-run.")
    sys.exit(1)

errors = []
for f in subprocess.check_output(["git", "ls-files"], text=True).splitlines():
    try:
        if f.endswith(".py"):
            import py_compile
            py_compile.compile(f, doraise=True)
        elif f.endswith(".json"):
            with open(f, encoding="utf-8") as fp:
                json.load(fp)
        elif f.endswith(".jsonc"):
            with open(f, encoding="utf-8") as fp:
                text = fp.read()
            try:
                json.loads(text)
            except json.JSONDecodeError:
                cleaned = "\n".join(
                    line for line in text.splitlines() if not line.strip().startswith("//")
                )
                json.loads(cleaned)
        elif f.endswith(".toml"):
            with open(f, "rb") as fp:
                tomllib.load(fp)
        elif f.endswith((".yml", ".yaml")):
            with open(f, encoding="utf-8") as fp:
                yaml.safe_load(fp)
        elif f.endswith(".xml") or (f.endswith(".conf") and f.startswith("files/desktop/etc/fonts/")):
            ET.parse(f)
    except Exception as e:
        errors.append(f"PARSE {f}: {e}")

if errors:
    for err in errors:
        print(f"[FAIL] {err}")
    sys.exit(1)
print("[OK] Python, YAML, JSON/JSONC, TOML, and XML syntax checks passed.")
PY
then
    FAILURES=$((FAILURES + 1))
fi

if command -v systemd-analyze >/dev/null 2>&1; then
    while IFS= read -r unit; do
        # Binaries shipped by the target image (flatpak, nvidia-smi, rclone...)
        # are absent in container environments; ignore only that known noise
        # and fail on any remaining verify output.
        if ! out="$(systemd-analyze verify "$unit" 2>&1)"; then
            filtered="$(printf '%s\n' "$out" | grep -vE "Command .* is not executable|\(man\)|Can't show " || true)"
            if [[ -n "$(printf '%s' "$filtered" | tr -d '[:space:]')" ]]; then
                fail "systemd-analyze verify failed: $unit"
                printf '%s\n' "$filtered"
            fi
        fi
    done < <(git ls-files | grep -E '^files/.*\.(service|timer|socket)$' || true)
else
    # MANDATORY: systemd unit syntax is unverifiable without it; fail loud.
    MANDATORY_MISSING="${MANDATORY_MISSING} systemd-analyze;"
    fail "Mandatory tool missing: systemd-analyze (systemd unit syntax validation cannot run; install systemd and re-run)"
fi

if command -v udevadm >/dev/null 2>&1; then
    while IFS= read -r rules; do
        [[ -n "$rules" ]] || continue
        # Polkit rules are JavaScript, not udev rules: never feed them to
        # udevadm verify (would false-FAIL on a valid .rules file).
        case "$rules" in
            *polkit-1/rules.d/*.rules) continue ;;
        esac
        udevadm verify "$rules" >/dev/null 2>&1 || fail "udevadm verify failed: $rules"
    done < <(git ls-files 'files/*.rules' 2>/dev/null)
else
    # OPTIONAL: udev rules are also covered indirectly by the syntax pass;
    # absence is warned about at the end, not counted as a failure.
    OPTIONAL_MISSING="${OPTIONAL_MISSING} udevadm;"
    echo "[WARN] Optional tool unavailable: udevadm (udev rules verify skipped)."
fi

if command -v visudo >/dev/null 2>&1; then
    visudo -cf files/base/etc/sudoers.d/60-bootc-nopasswd >/dev/null 2>&1 || fail "visudo check failed: files/base/etc/sudoers.d/60-bootc-nopasswd"
else
    # OPTIONAL: single small sudoers file; warned about, not a failure.
    OPTIONAL_MISSING="${OPTIONAL_MISSING} visudo;"
    echo "[WARN] Optional tool unavailable: visudo (sudoers check skipped)."
fi

if command -v bluebuild >/dev/null 2>&1; then
    for recipe in recipes/recipe-*.yml; do
        if out="$(bluebuild validate "$recipe" 2>&1)"; then
            echo "[OK] Validated $recipe"
        else
            fail "bluebuild validate failed: $recipe"
            printf '%s\n' "$out"
        fi
    done
else
    # MANDATORY: recipe schema validation is a core local check; the CLI
    # version is pinned via cli_version in build.yml (single source).
    MANDATORY_MISSING="${MANDATORY_MISSING} bluebuild;"
    fail "Mandatory tool missing: bluebuild CLI (bluebuild validate cannot run; install the version pinned as cli_version in .github/workflows/build.yml, see docs/BUILDING.md)"
fi

echo "=== [2/5] Recipe & Overlay Integrity (ex-validate.yml, local-only) ==="
# (i)+(ii) parsed references (PyYAML is mandatory; see section 1) plus the
# analogous dnf repo-file basename check. A missing reference would only
# surface at image-build time without this.
if ! python3 - <<'PY'
import sys
from pathlib import Path

try:
    import yaml
except ImportError:
    print("[FAIL] Mandatory tool missing: PyYAML (python3 module 'yaml'); "
          "recipe reference checks cannot run. Install PyYAML and re-run.")
    sys.exit(1)

errors = []
recipes = sorted(Path("recipes").glob("recipe-*.yml"))
if not recipes:
    errors.append("PARSE recipes: no recipes/recipe-*.yml found")

# Basenames available under files/ (dnf modules resolve repo files by basename).
files_basenames = {p.name for p in Path("files").rglob("*") if p.is_file()}

def modules_of(path):
    with open(path, encoding="utf-8") as fp:
        doc = yaml.safe_load(fp) or {}
    return doc.get("modules") or []

for recipe in recipes:
    for mod in modules_of(recipe):
        if isinstance(mod, dict) and "from-file" in mod:
            ref = str(mod["from-file"])
            if not (Path("recipes") / ref).is_file():
                errors.append(f"MISSING from-file '{ref}' referenced by {recipe} (expected recipes/{ref})")

# Every YAML under recipes/ (top level and modules/) may declare type: files
# sources (files/<source>/) and dnf repo files (by basename under files/).
for yml in sorted(Path("recipes").rglob("*.yml")):
    for mod in modules_of(yml):
        if not isinstance(mod, dict):
            continue
        if mod.get("type") == "files":
            for entry in mod.get("files") or []:
                source = str(entry.get("source", ""))
                if not source or not (Path("files") / source).is_dir():
                    errors.append(f"MISSING files source '{source}' in {yml} (expected directory files/{source})")
        if mod.get("type") == "dnf":
            dnf_files = ((mod.get("repos") or {}).get("files")) or []
            for name in dnf_files:
                if Path(str(name)).name not in files_basenames:
                    errors.append(f"MISSING dnf repo file '{name}' in {yml} (no file with that basename under files/)")

if errors:
    for err in errors:
        print(f"[FAIL] {err}")
    sys.exit(1)
print("[OK] from-file references, files/ module sources and dnf repo files resolved.")
PY
then
    FAILURES=$((FAILURES + 1))
fi

# (ii-bis) Base image pin guard: BlueBuild recipe v1 joins `base-image` and
# `image-version` with ":" (recipe/src/recipe_v1.rs base_image_ref), so a tag
# or @sha256 digest in `base-image` renders `repo@sha256:...:45` and both
# `bluebuild generate` and `build` abort with "invalid reference format"
# (`bluebuild validate` alone does NOT catch it). The digest is pinned by
# BlueBuild itself at generate time (ARG BASE_IMAGE="repo@sha256:<digest>"),
# so the recipes must keep a bare repository name and a numeric
# `image-version`, identical across both flavors.
if ! python3 - <<'PY'
import re, sys
from pathlib import Path

try:
    import yaml
except ImportError:
    print("[FAIL] Mandatory tool missing: PyYAML (python3 module 'yaml'); "
          "base image pin guard cannot run. Install PyYAML and re-run.")
    sys.exit(1)

errors = []
pinned = {}
for recipe in sorted(Path("recipes").glob("recipe-*.yml")):
    with open(recipe, encoding="utf-8") as fp:
        doc = yaml.safe_load(fp) or {}
    base = str(doc.get("base-image", ""))
    version = str(doc.get("image-version", ""))
    last = base.rsplit("/", 1)[-1]
    if "@" in base or ":" in last:
        errors.append(
            f"UNSUPPORTED base-image pin in {recipe}: '{base}' carries a tag/digest; "
            "recipe v1 appends ':image-version', which makes the reference invalid "
            "for bluebuild generate/build. Keep the bare repository and pin the "
            "digest via image-version bump (see docs/BUILDING.md 'Manual pin bump routine')."
        )
    if not re.fullmatch(r"[0-9]+", version):
        errors.append(
            f"INVALID image-version in {recipe}: '{version}' (expected a numeric "
            "Fedora major tag such as 45)"
        )
    pinned[recipe.name] = (base, version)

if len(set(pinned.values())) > 1:
    errors.append(
        "BASE MISMATCH: both recipes must declare the same base-image and "
        f"image-version, found {pinned}"
    )

if errors:
    for err in errors:
        print(f"[FAIL] {err}")
    sys.exit(1)
print("[OK] Base image: bare repository + numeric image-version (digest pinned at generate time).")
PY
then
    FAILURES=$((FAILURES + 1))
fi

# (ii-quater) ROCm HSA override consistency guard: the RX 6600 XT needs
# HSA_OVERRIDE_GFX_VERSION=10.3.0 (gfx1032 -> gfx1030) on the host
# (environment.d) AND on every CDI device entry (amdgpu.yaml); a drift
# between those copies silently breaks ROCm/HIP in containers.
if ! python3 - <<'PY'
import re, sys
from pathlib import Path

env_file = Path("files/rocm/usr/lib/environment.d/60-rocm.conf")
cdi_file = Path("files/rocm/etc/cdi/amdgpu.yaml")
errors = []
if not env_file.is_file():
    errors.append(f"MISSING ROCm env file: {env_file}")
if not cdi_file.is_file():
    errors.append(f"MISSING ROCm CDI spec: {cdi_file}")
if not errors:
    env_vals = re.findall(r'^HSA_OVERRIDE_GFX_VERSION=([^\s#]+)', env_file.read_text(encoding="utf-8"), re.M)
    cdi_text = cdi_file.read_text(encoding="utf-8")
    cdi_vals = re.findall(r'HSA_OVERRIDE_GFX_VERSION=([^"\s\\]+)', cdi_text)
    device_count = len(re.findall(r'^\s*-\s+name:', cdi_text, re.M))
    if len(env_vals) != 1:
        errors.append(f"HSA_OVERRIDE_GFX_VERSION in {env_file}: expected exactly 1 assignment, found {len(env_vals)}")
    if len(cdi_vals) != device_count or device_count == 0:
        errors.append(f"HSA_OVERRIDE_GFX_VERSION in {cdi_file}: expected one entry per CDI device ({device_count}), found {len(cdi_vals)}")
    values = set(env_vals) | set(cdi_vals)
    if len(values) > 1:
        errors.append(f"HSA_OVERRIDE_GFX_VERSION drift across {env_file} and {cdi_file}: {sorted(values)}")
if errors:
    for err in errors:
        print(f"[FAIL] {err}")
    sys.exit(1)
print(f"[OK] ROCm HSA_OVERRIDE_GFX_VERSION consistent ({env_vals[0]}) across environment.d and {device_count} CDI devices.")
PY
then
    FAILURES=$((FAILURES + 1))
fi

# (ii-ter) repo_gpgcheck guard (KIN2-01, Onda B V3): metadata unsigned is an
# accepted, documented risk (SECURITY.md) for exactly two third-party repos
# in the allowlist below (review at each Fedora major bump; next: F46,
# 2027-06-11). Any OTHER repo file shipping repo_gpgcheck=0 fails here
# instead of entering silently.
GPGCHECK_ALLOWLIST="terra.repo tailscale.repo"
for repo_file in files/dnf/*.repo; do
    value="$(grep -E '^[[:space:]]*repo_gpgcheck[[:space:]]*=' "$repo_file" | tail -n 1 | cut -d= -f2 | tr -d ' \t\r')"
    case " $GPGCHECK_ALLOWLIST " in
        *" $(basename "$repo_file") "*) continue ;;
    esac
    if [[ "$value" == "0" ]]; then
        fail "repo_gpgcheck=0 em $repo_file fora da allowlist (KIN2-01); se intencional, adicione a allowlist datada neste guarda"
    fi
done

# (iii) Cross-domain overlay collisions: files/<domain>/<path> must be unique
# per target path, otherwise overlay order silently decides the winner.
# Union of tracked files and the working tree, so a not-yet-added file in a
# second domain is caught locally before it is committed.
dupes="$( { git ls-files 'files/*'; find files -type f -print 2>/dev/null; } | sort -u | sed 's|^files/[^/]*/||' | sort | uniq -d)"
if [[ -n "$dupes" ]]; then
    fail "Target-path collisions across files/ domains:"
    printf '%s\n' "$dupes"
else
    echo "[OK] No cross-domain target collisions in files/ overlays."
fi

# (iv) The 5 podman greeter guards must exist and be byte-identical.
guard_files=(
    files/base/usr/lib/systemd/user/podman.service.d/60-greeter-guard.conf
    files/base/usr/lib/systemd/user/podman.socket.d/60-greeter-guard.conf
    files/base/usr/lib/systemd/user/podman-restart.service.d/60-greeter-guard.conf
    files/base/usr/lib/systemd/user/podman-auto-update.service.d/60-greeter-guard.conf
    files/base/usr/lib/systemd/user/podman-auto-update.timer.d/60-greeter-guard.conf
)
guard_count=0
for guard in "${guard_files[@]}"; do
    if [[ -f "$guard" ]]; then
        guard_count=$((guard_count + 1))
    else
        fail "Missing podman greeter guard (expected exactly 5): $guard"
    fi
done
if [[ "$guard_count" -eq "${#guard_files[@]}" ]]; then
    guard_drift=0
    for guard in "${guard_files[@]:1}"; do
        if ! cmp -s "${guard_files[0]}" "$guard"; then
            fail "Podman greeter guard drift: $guard differs from ${guard_files[0]} (all 5 must be byte-identical)"
            guard_drift=1
        fi
    done
    [[ "$guard_drift" -eq 0 ]] && echo "[OK] All 5 podman greeter guards are byte-identical."
fi

# (v) NVIDIA kargs asserts: exactly one `kargs =` key and no
# nvidia-drm.modeset (the repo TOML must overwrite the akmods-generated one).
kargs_file="files/nvidia/usr/lib/bootc/kargs.d/00-bluebuild-nvidia-kargs.toml"
if [[ ! -f "$kargs_file" ]]; then
    fail "Missing NVIDIA kargs file: $kargs_file"
else
    kargs_count="$(grep -c '^kargs =' "$kargs_file" || true)"
    if [[ "$kargs_count" != "1" ]]; then
        fail "Expected exactly 1 'kargs =' key in $kargs_file, found $kargs_count"
    fi
    if grep -q 'nvidia-drm\.modeset' "$kargs_file"; then
        fail "Forbidden 'nvidia-drm.modeset' found in $kargs_file (headless NVIDIA isolation)"
    fi
    if [[ "$kargs_count" == "1" ]] && ! grep -q 'nvidia-drm\.modeset' "$kargs_file"; then
        echo "[OK] NVIDIA kargs: single 'kargs =' key, no nvidia-drm.modeset."
    fi
fi

# BlueBuild CLI version single-source guard: cli_version in build.yml is the
# SSOT; docs/BUILDING.md derives the installer tag from it. Any literal
# blue-build/cli:<tag>-installer in README.md or docs/BUILDING.md must match that version.
cli_version="$(sed -nE 's/^[[:space:]]*cli_version:[[:space:]]*//p' .github/workflows/build.yml | head -n 1)"
if [[ -z "$cli_version" ]]; then
    fail "Could not determine BlueBuild CLI version: no cli_version in .github/workflows/build.yml"
else
    version_drift=0
    while IFS= read -r installer_ref; do
        [[ -n "$installer_ref" ]] || continue
        # Derived references (e.g. ${CLI_VERSION}-installer in docs/BUILDING.md)
        # are the recommended form and cannot drift.
        [[ "$installer_ref" == *'$'* ]] && continue
        if [[ "$installer_ref" != "blue-build/cli:${cli_version}-installer" ]]; then
            fail "BlueBuild CLI version drift: docs/BUILDING.md references $installer_ref but build.yml cli_version is $cli_version (SSOT)"
            version_drift=1
        fi
    done < <(grep -hoE 'blue-build/cli:[^`[:space:]]+-installer' README.md docs/BUILDING.md 2>/dev/null || true)
    [[ "$version_drift" -eq 0 ]] && echo "[OK] BlueBuild CLI version source: build.yml cli_version=$cli_version (docs/BUILDING.md must derive, not duplicate)."
fi

echo "=== [3/5] Documentation Coverage (PROJECTS.md) ==="
if ! python3 - <<'PY'
import subprocess, sys
files = subprocess.check_output(["git", "ls-files"], text=True).splitlines()
with open("PROJECTS.md", encoding="utf-8") as f:
    pm = f.read()
missing = [x for x in files if x not in pm]
if missing:
    print("[FAIL] Files missing in PROJECTS.md (full path required):", missing)
    sys.exit(1)
print(f"[OK] PROJECTS.md covers 100% of {len(files)} tracked files.")
PY
then
    FAILURES=$((FAILURES + 1))
fi
}

# Mandatory/optional tool summary: printed by both callers right before the
# verdict so `--summary` reports missing prerequisites consistently.
# These recap lines use [TOOL-STATUS], not [FAIL]/[WARN]: the per-tool
# failures/warnings were already counted (and printed) in their section, so
# counting the recap again would double the total and misattribute it to the
# last section executed. `audit_summary_run` prints them but never counts them.
audit_tool_status() {
    if [[ -n "$MANDATORY_MISSING" ]]; then
        echo "[TOOL-STATUS] Mandatory tools missing (validation incomplete; above checks failed):$MANDATORY_MISSING"
        echo "[TOOL-STATUS] Install the mandatory tools listed above (see docs/BUILDING.md 'Local validation') and re-run."
    fi
    if [[ -n "$OPTIONAL_MISSING" ]]; then
        echo "[TOOL-STATUS] Optional checks skipped (tool unavailable, not a failure):$OPTIONAL_MISSING"
    fi
}

# Final verdict + exit status (the summary filter keys off the "=== Audit " prefix).
audit_verdict() {
    if [[ "$FAILURES" -gt 0 ]]; then
        echo "=== Audit Finished with ${FAILURES} failure(s) ==="
        exit 1
    fi
    echo "=== Audit Completed Cleanly ==="
}

# --summary support, shared by both callers: re-run the given entry point with
# stdout+stderr buffered, then print only [FAIL]/[WARN] lines (plus the
# uncounted [TOOL-STATUS] recap), per-section counts and the final verdict.
# Totals therefore match both the full-mode verdict and a [FAIL]/[WARN] line
# count of the full output. The volatile "[HOST] Cmdline:" line is
# suppressed and the buffered run's exit code is preserved.
audit_summary_run() {
    local self="$1"
    local summary_tmp summary_rc
    summary_tmp="$(mktemp "${TMPDIR:-/tmp}/kinoite-audit.XXXXXX")"
    if _AUDIT_SUMMARY_BUFFERED=1 "$self" >"$summary_tmp" 2>&1; then
        summary_rc=0
    else
        summary_rc=$?
    fi
    awk -v rc="$summary_rc" '
        /^\[HOST\] Cmdline:/ { next }
        /^=== \[[1-5]\/5\]/ {
            sec = substr($0, 5, 5)
            seen[sec] = 1
            next
        }
        /^\[TOOL-STATUS\]/ { print; next }
        /^\[FAIL\] Mandatory tools missing|^\[FAIL\] Install the mandatory tools|^\[WARN\] Optional checks skipped/ { print; next }
        /^\[FAIL\]/ { print; fail[sec]++; total_fail++; next }
        /^\[WARN\]/ { print; warn[sec]++; total_warn++; next }
        /^=== Audit / { verdict = $0 }
        END {
            for (i = 1; i <= 5; i++) {
                s = "[" i "/5]"
                if (seen[s]) {
                    printf "[SUMMARY] %s FAIL=%d WARN=%d\n", s, fail[s] + 0, warn[s] + 0
                } else {
                    printf "[SUMMARY] %s not run\n", s
                }
            }
            if (fail[""] + warn[""] > 0) {
                printf "[SUMMARY] pre-checks FAIL=%d WARN=%d\n", fail[""] + 0, warn[""] + 0
            }
            printf "[SUMMARY] total FAIL=%d WARN=%d\n", total_fail + 0, total_warn + 0
            if (verdict != "") {
                print verdict
            } else {
                printf "=== Audit Finished with failure(s) (early exit, exit %d) ===\n", rc
            }
        }
    ' "$summary_tmp"
    rm -f "$summary_tmp"
    exit "$summary_rc"
}
