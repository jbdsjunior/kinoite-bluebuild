#!/usr/bin/env bash
# Compare two published images of the same flavor: total size, layer count and
# how much a client actually has to download to move from A to B.
#
#   ./scripts/compare-image-delta.sh 3759e49-45 782e3e5-45
#   IMAGE_REPO=ghcr.io/jbdsjunior/kinoite-amd ./scripts/compare-image-delta.sh A B
#
# Why this exists: rechunked images (`build_chunked_oci`) trade layer count for
# update size, and the layer-plan baseline (`rechunk_clear_plan`) decides how
# much of that is reused between builds. Measuring it after each build keeps
# that trade-off auditable instead of anecdotal.
#
# Read-only: only manifests/configs are inspected, no image is pulled. Public
# GHCR images need no credentials, so this runs from the Distrobox or the host.
set -euo pipefail

IMAGE_REPO="${IMAGE_REPO:-ghcr.io/jbdsjunior/kinoite-cuda}"
PLATFORM_ARCH="${PLATFORM_ARCH:-amd64}"

if [[ $# -ne 2 ]]; then
    echo "usage: $0 <tag|digest-a> <tag|digest-b>" >&2
    echo "  env: IMAGE_REPO (default: $IMAGE_REPO), PLATFORM_ARCH (default: $PLATFORM_ARCH)" >&2
    exit 2
fi
if ! command -v skopeo >/dev/null 2>&1; then
    echo "error: skopeo not found (install it or run this on the host)" >&2
    exit 2
fi

python3 -I - "$IMAGE_REPO" "$PLATFORM_ARCH" "$1" "$2" <<'PY'
import json
import subprocess
import sys

repo, arch, ref_a, ref_b = sys.argv[1:5]


def skopeo_raw(image_ref):
    result = subprocess.run(
        ["skopeo", "inspect", "--raw", image_ref],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise SystemExit(
            f"error: skopeo could not read {image_ref}: "
            f"{result.stderr.strip() or 'unknown error'}"
        )
    return json.loads(result.stdout)


def image_ref(name):
    if name.startswith("sha256:"):
        return f"docker://{repo}@{name}"
    return f"docker://{repo}:{name}"


def layers(name):
    reference = image_ref(name)
    manifest = skopeo_raw(reference)
    if "manifests" in manifest:
        digest = next(
            (
                entry["digest"]
                for entry in manifest["manifests"]
                if entry.get("platform", {}).get("architecture") == arch
            ),
            None,
        )
        if digest is None:
            raise SystemExit(f"error: {reference} has no {arch} manifest")
        manifest = skopeo_raw(f"docker://{repo}@{digest}")
    return {layer["digest"]: layer["size"] for layer in manifest.get("layers", [])}


def gb(value):
    return f"{value / 1e9:.2f} GB"


def mb(value):
    return f"{value / 1e6:.1f} MB"


layers_a = layers(ref_a)
layers_b = layers(ref_b)
if not layers_a or not layers_b:
    raise SystemExit("error: one of the images has no layers to compare")

shared = set(layers_a) & set(layers_b)
delta = {digest: size for digest, size in layers_b.items() if digest not in shared}
total_shared = sum(layers_b[digest] for digest in shared)
total_delta = sum(delta.values())
total_b = sum(layers_b.values())

print(f"repo: {repo} (linux/{arch})")
print(f"A {ref_a:14} camadas={len(layers_a):3} comprimido={gb(sum(layers_a.values()))}")
print(f"B {ref_b:14} camadas={len(layers_b):3} comprimido={gb(total_b)}")
print(
    f"compartilhadas: {len(shared)} camadas / {gb(total_shared)}"
    f" ({100 * total_shared / total_b:.1f}% de B)"
)
print(
    f"delta A->B: {len(delta)} camadas novas / {mb(total_delta)}"
    f" ({100 * total_delta / total_b:.1f}% de B)"
)
if delta:
    biggest = max(delta.items(), key=lambda item: item[1])
    print(f"maior camada nova: {biggest[0][7:19]}... {mb(biggest[1])}")
PY
