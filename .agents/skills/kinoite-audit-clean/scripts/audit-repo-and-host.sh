#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$ROOT_DIR"

FAILURES=0

fail() {
    echo "[FAIL] $*"
    FAILURES=$((FAILURES + 1))
}

echo "=== [1/4] Syntax & Permissions Validation ==="
while IFS= read -r file; do
    case "$file" in
        files/base/usr/bin/*|files/shell/etc/profile.d/*|.agents/skills/*/scripts/*.sh)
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
done < <(git ls-files)

python3 - <<'PY'
import glob, json, py_compile, subprocess, sys, tomllib, xml.etree.ElementTree as ET

errors = []
for f in subprocess.check_output(["git", "ls-files"], text=True).splitlines():
    if f.endswith(".py"):
        try:
            py_compile.compile(f, doraise=True)
        except Exception as e:
            errors.append(f"PY {f}: {e}")
    elif f.endswith(".json") or f.endswith(".jsonc"):
        if f.endswith(".json"):
            try:
                with open(f, encoding="utf-8") as fp:
                    json.load(fp)
            except Exception as e:
                errors.append(f"JSON {f}: {e}")
    elif f.endswith(".toml"):
        try:
            with open(f, "rb") as fp:
                tomllib.load(fp)
        except Exception as e:
            errors.append(f"TOML {f}: {e}")
    elif f.endswith(".xml") or f.endswith(".conf") and f.startswith("files/desktop/etc/fonts/"):
        try:
            ET.parse(f)
        except Exception as e:
            errors.append(f"XML {f}: {e}")

if errors:
    for err in errors:
        print(f"[FAIL] {err}")
    sys.exit(1)
print("[OK] Python, JSON, TOML, and XML syntax checks passed.")
PY

if command -v bluebuild >/dev/null 2>&1; then
    for recipe in recipes/recipe-*.yml; do
        bluebuild validate "$recipe" >/dev/null && echo "[OK] Validated $recipe" || fail "bluebuild validate failed: $recipe"
    done
else
    echo "[SKIP] bluebuild CLI not available in this environment."
fi

echo "=== [2/4] Documentation Coverage (PROJECTS.md) ==="
python3 - <<'PY'
import subprocess, sys
files = subprocess.check_output(["git", "ls-files"], text=True).splitlines()
with open("PROJECTS.md", encoding="utf-8") as f:
    pm = f.read()
missing = [x for x in files if x not in pm and x.split("/")[-1] not in pm]
if missing:
    print("[FAIL] Files missing in PROJECTS.md:", missing)
    sys.exit(1)
print(f"[OK] PROJECTS.md covers 100% of {len(files)} tracked files.")
PY

echo "=== [3/4] Host Baseline Inspection (Read-Only) ==="
HOST_ROOT=""
if [[ -d /run/host/root/usr ]]; then
    HOST_ROOT="/run/host/root"
elif [[ -d /usr/lib/systemd/system ]]; then
    HOST_ROOT=""
fi

if [[ -r "${HOST_ROOT}/etc/os-release" ]]; then
    grep -E '^(PRETTY_NAME|VERSION_ID)=' "${HOST_ROOT}/etc/os-release" | sed 's/^/[HOST] /' || true
fi
echo "[HOST] Kernel: $(uname -r)"
echo "[HOST] Cmdline: $(cat /proc/cmdline 2>/dev/null || echo 'unavailable')"

echo "=== [4/4] Upstream Overlap & Broken Unit Reference Hints ==="
while IFS= read -r unit_file; do
    [[ -f "$unit_file" ]] || continue
    while IFS= read -r ref; do
        [[ -z "$ref" ]] && continue
        if [[ "$ref" == *.service || "$ref" == *.target ]]; then
            if [[ ! -e "${HOST_ROOT}/usr/lib/systemd/system/${ref}" && ! -e "files/base/usr/lib/systemd/system/${ref}" ]]; then
                echo "[INFO] ${unit_file} references '${ref}' (not found in ${HOST_ROOT:-/}/usr/lib/systemd/system)"
            fi
        fi
    done < <(sed -nE 's/^(After|Wants|Requires)=//p' "$unit_file" | tr ' ' '\n')
done < <(find files -type f \( -name "*.service" -o -name "*.timer" -o -name "*.conf" \) 2>/dev/null)

if [[ -n "$HOST_ROOT" ]]; then
    for rel in \
        usr/lib/systemd/system/bootc-update-ca-trust.service \
        usr/lib/systemd/system/bootc-update-crypto-policies.service \
        usr/lib/systemd/system/fstrim.service \
        usr/lib/sysctl.d/50-default.conf \
        usr/lib/modprobe.d/nvidia.conf; do
        if [[ -e "${HOST_ROOT}/${rel}" ]]; then
            echo "[HOST] Upstream path present: ${HOST_ROOT}/${rel}"
        fi
    done
    if [[ -d "${HOST_ROOT}/usr/share/vulkan/icd.d" ]]; then
        echo "[HOST] Vulkan ICDs: $(ls "${HOST_ROOT}/usr/share/vulkan/icd.d" | tr '\n' ' ')"
    fi
fi

if [[ "$FAILURES" -gt 0 ]]; then
    echo "=== Audit Finished with ${FAILURES} failure(s) ==="
    exit 1
fi
echo "=== Audit Completed Cleanly ==="
