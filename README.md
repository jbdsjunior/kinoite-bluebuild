<div align="center">

![Status-Updates](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/check-updates.yml/badge.svg)
![Status-Build](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/build.yml/badge.svg)

# Fedora Kinoite Custom (BlueBuild)

</div>

Immutable OCI image based on **Fedora Kinoite 45 (KDE Plasma 6 / Wayland)**, built with BlueBuild for AMD Zen 3 + RDNA2 workstations, virtualization (KVM), containerized ROCm/HIP AI inference, and DevSecOps workloads.

---

## Overview

| Variant        | Base Image                      | Target                                   | Hardware Baseline                                                    |
| :------------- | :------------------------------ | :--------------------------------------- | :------------------------------------------------------------------- |
| `kinoite-amd`  | `quay.io/fedora-ostree-desktops/kinoite:45` | `ghcr.io/jbdsjunior/kinoite-amd:latest`  | AMD Ryzen 9 5950X + Radeon RX 6600 XT + 64 GB DDR4                   |
| `kinoite-cuda` | `quay.io/fedora-ostree-desktops/kinoite:45` | `ghcr.io/jbdsjunior/kinoite-cuda:latest` | AMD display (RDNA2) + NVIDIA compute (CUDA/akmods) + 64 GB DDR4      |

> [!WARNING]
> This profile is calibrated for workstations with **64 GB RAM** (32 GB ZRAM `zstd` swap, Btrfs NoCOW rules, and Zen 3/RDNA2 tuning). A LUKS2-encrypted installation is required for TPM2 unlock (see `docs/POST_INSTALL.md` §2). See [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md).

```mermaid
flowchart LR
    U[Upstream Kinoite:45] -->|every 6h: digest + kernel + 14d age, 24h debounce| C[check-updates.yml]
    C -->|dispatch| B[build.yml: BlueBuild + Cosign/SLSA]
    B --> G[GHCR :latest]
    G -->|bootc switch --enforce| M[Machine: bootc + Flatpak timers]
```

---

## Quick Start

The deployment uses a two-stage transition: the initial switch bootstraps the system and provisions the Cosign public keys embedded in the custom image; the post-boot switch locks signature verification (`--enforce-container-sigpolicy`) for all subsequent updates.

### 1) Initial Switch (From Stock Fedora Kinoite)

```bash
# AMD-only variant (default)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest

# CUDA variant (AMD display + headless NVIDIA compute)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-cuda:latest

systemctl reboot
```

### 2) Enforce Cryptographic Signature Verification (Post-Boot)

After booting into the custom image, lock updates to verified Cosign signatures:

```bash
# AMD-only variant
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest

# CUDA variant
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-cuda:latest
```

### 3) Post-installation & Maintenance

Full operational guide (partitioning, TPM 2.0 PCR 7+14 unlock with optional PIN, Rclone FUSE, ROCm CDI, and recovery): [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md).

---

## Rollback and Recovery

```bash
# Atomic rollback to previous deployment
sudo bootc rollback

# Revert to upstream stock Fedora Kinoite
sudo bootc switch quay.io/fedora-ostree-desktops/kinoite:45
```

---

## Repository Structure

| Path | Purpose |
| :--- | :--- |
| [`PROJECTS.md`](PROJECTS.md) | Complete linear catalog of project architecture, hardware, and per-file directives |
| [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md) | Operational post-install guide (TPM 2.0, Rclone FUSE, maintenance, recovery, default behaviors) |
| [`SECURITY.md`](SECURITY.md) | Cosign signature verification policy, workflow permissions and vulnerability reporting |
| [`cosign.pub`](cosign.pub) | Public Cosign verification key (the signing key lives in `SIGNING_SECRET`) |
| [`recipes/`](recipes/) | Declarative BlueBuild OCI recipes (`recipe-amd.yml`, `recipe-cuda.yml`, `modules/*.yml` — 10 modules) |
| [`files/base/`](files/base/) | Core system overlays (sysctl, tmpfiles, systemd, udev, ZRAM, security) and `kinoite-setup-tpm` |
| [`files/desktop/`](files/desktop/) | Desktop overlays (KDE Plasma KWin placement, fonts, Konsole, Flatpak timers) |
| [`files/shell/`](files/shell/) | Shell & CLI overlays (`profile.d` prompt/aliases, Starship, Fastfetch, Topgrade) |
| [`files/rclone/`](files/rclone/) | Cloud storage overlays (Rclone user service and Google Drive / OneDrive profiles) |
| [`files/virt/`](files/virt/) | Virtualization overlays (KVM/libvirt polkit rule and user VM Btrfs NoCOW) |
| [`files/rocm/`](files/rocm/) | AMD ROCm/HIP compute overlays (CDI `amdgpu.yaml`, `HSA_OVERRIDE_GFX_VERSION`) |
| [`files/tailscale/`](files/tailscale/) | Tailscale mesh VPN overlays (`firewalld` trusted zone for `tailscale0`) |
| [`files/nvidia/`](files/nvidia/) | CUDA-flavor NVIDIA overlays (MOK certificate, headless compute isolation guards, and CUDA NoCOW cache) |
| [`files/dnf/`](files/dnf/) | External repository definitions (Tailscale, Terra) |
| [`scripts/`](scripts/) | Tracked local validation entry point ([`validate.sh`](scripts/validate.sh)), the shared check module ([`lib/audit-checks.sh`](scripts/lib/audit-checks.sh)) and the image-delta report ([`compare-image-delta.sh`](scripts/compare-image-delta.sh)) |
| [`.github/workflows/`](.github/workflows/) | Image build (manual/upstream-triggered), scheduled freshness check (every 6h) and registry cleanup |

## Builds

Image builds run manually (`workflow_dispatch` of `build.yml`, pick `all`, `amd`
or `cuda`) or are dispatched by `check-updates.yml`. Images are rechunked from
the final filesystem (`build_chunked_oci`) and pushed with zstd compression.
Every 6 hours the check
compares the base image name/digest labels published to GHCR against the
current upstream tag resolution, forces a rebuild when the published image
is older than 14 days, and holds the `cuda` flavor until the akmods kernel
(`ostree.linux`) matches the base kernel. Validation is local-only by
policy: no workflow validates on push/PR.

### Local validation

Validation is local-only by policy (no CI workflow validates on push/PR).
The stable, tracked entry point is [`scripts/validate.sh`](scripts/validate.sh):

```bash
./scripts/validate.sh
```

It execs the local auditor (`.agents/skills/kinoite-audit-clean/scripts/audit-repo-and-host.sh`,
kept local-only by `.gitignore`) when that file is present, passing the
arguments through. On a clean clone it instead runs the tracked embedded
audit, which shares the check module
[`scripts/lib/audit-checks.sh`](scripts/lib/audit-checks.sh) with the local
auditor, so sections [1/5]-[3/5] are byte-for-byte the same code in both
modes. The local auditor adds [4/5] read-only host baseline inspection and
[5/5] unit-reference checks, which need the booted host view.

Routine checks run in `--summary` mode by default (only `[FAIL]`/`[WARN]` lines plus the uncounted `[TOOL-STATUS]` recap, per-section counts and the final verdict; exit code preserved) — use `--verbose` (`VALIDATE_VERBOSE=1`) for the full output when investigating a failure (Onda A V3, KIN2-05).

It checks, without building an image: shell syntax and executable bits;
YAML/JSON/JSONC/TOML/XML syntax; `bluebuild validate` on both recipes;
the base-image pin guard (`base-image` must stay a bare repository name
with a numeric `image-version` — see the pin bump routine below);
existence of every `from-file` module reference in the recipes and of
every `files/<source>/` directory used by `type: files` modules (plus
`dnf` repo files resolved by basename under `files/`); cross-domain
target-path collisions between the `files/` overlays; byte-identity of
the five `podman*.d/60-greeter-guard.conf` guards; the NVIDIA kargs
asserts (exactly one `kargs =` key and no `nvidia-drm.modeset` in
`00-bluebuild-nvidia-kargs.toml`); `systemd-analyze verify` on shipped
units; and 100% coverage of tracked files in `PROJECTS.md`. Host
inspection is read-only and degrades to a warning when `/run/host` is
absent (e.g. in a container).

Prerequisites:

- **Mandatory** (absence fails loudly with exit != 0 and an explicit
  `[FAIL] Mandatory tool missing: ...` — never a silent skip): `git`,
  `python3` with PyYAML, `systemd-analyze`, and the BlueBuild CLI.
- **Optional** (absence is a `[WARN]` at the end, not a failure):
  `udevadm`, `visudo`.

The BlueBuild CLI version has a single source of truth: `cli_version`
in [`.github/workflows/build.yml`](.github/workflows/build.yml)
(Dependabot does not cover that input; bump it there). Derive the
installer image tag from it instead of hard-coding a version — e.g.
to run `bluebuild validate` standalone:

```bash
CLI_VERSION="$(sed -nE 's/^[[:space:]]*cli_version:[[:space:]]*//p' .github/workflows/build.yml | head -n 1)"
docker create --name bluebuild-installer "ghcr.io/blue-build/cli:${CLI_VERSION}-installer"
docker cp bluebuild-installer:/out/bluebuild /usr/local/bin/bluebuild
docker rm bluebuild-installer
bluebuild validate recipes/recipe-amd.yml
bluebuild validate recipes/recipe-cuda.yml
```

(The audit script runs `bluebuild validate` itself and fails on any
drift between `build.yml` and a hard-coded installer tag in this file.)

#### Manual pin bump routine (no Dependabot coverage)

Two pins are bumped manually; Dependabot covers only GitHub Actions
(`.github/dependabot.yml`, weekly):

- **BlueBuild CLI (`cli_version` in `build.yml`):** the repo owner
  reviews it monthly and before any manual `workflow_dispatch` build.
  Compare against the latest stable BlueBuild CLI release, bump only
  that line, then run the local audit (`bluebuild validate` on both
  recipes). The build itself re-verifies the installer via the existing
  `verify_install: true` (SLSA/Cosign) — do not disable it to bump.
  `cli_version` is a tag-only input of `blue-build/github-action` (the
  action ref itself is SHA-pinned), so the installer cannot be pinned by
  digest here — open item. To read the digest of the currently pinned
  installer tag:

  ```bash
  skopeo inspect --format '{{.Digest}}' \
    "docker://ghcr.io/blue-build/cli:${CLI_VERSION}-installer"
  ```
- **Base image (`image-version` in both recipes):** the recipes
  deliberately keep a bare repository name plus a numeric `image-version`.
  BlueBuild resolves `base-image:image-version` to a digest once per build
  and pins it in the generated Containerfile
  (`ARG BASE_IMAGE="...@sha256:<digest>"`) and in the
  `org.opencontainers.image.base.digest` label, so every build is already
  digest-pinned. Never add `@sha256:` or a tag to `base-image`: recipe v1
  appends `:image-version`, and `bluebuild generate`/`build` then abort
  with `invalid reference format` (while `bluebuild validate` still
  reports the recipe as valid), so the local audit fails on it; a pinned
  digest would also freeze the 6-hourly gate below, which would keep
  reporting "up to date" forever. The only real exception is a recipe v2
  migration (`base.image.digest`), which would trade automatic upstream
  tracking for a frozen base and is out of scope here.

  Read the amd64 manifest digest currently published for the tag
  (anonymous quay access, no credentials needed):

  ```bash
  TAG="$(sed -nE 's/^image-version:[[:space:]]*//p' recipes/recipe-amd.yml)"
  curl -fsSL -H 'Accept: application/vnd.oci.image.index.v1+json' \
    "https://quay.io/v2/fedora-ostree-desktops/kinoite/manifests/${TAG}" \
    | jq -r '.manifests[]
        | select(.platform.os == "linux" and .platform.architecture == "amd64")
        | .digest'
  ```

  The digest of the tag itself (the value written to
  `org.opencontainers.image.base.digest`, i.e. what `check-updates.yml`
  compares) is the `Docker-Content-Digest` header of that same request:

  ```bash
  curl -fsSI -H 'Accept: application/vnd.oci.image.index.v1+json' \
    "https://quay.io/v2/fedora-ostree-desktops/kinoite/manifests/${TAG}" \
    | grep -i '^docker-content-digest'

  # equivalent, resolved by skopeo for linux/amd64:
  skopeo inspect --override-os linux --override-arch amd64 \
    "docker://quay.io/fedora-ostree-desktops/kinoite:${TAG}" | jq -r .Digest
  ```

  Bumping the base means changing `image-version` in both recipes (never a
  digest) and following the Fedora migration checklist below.

  `check-updates.yml` (every 6 hours, 24h debounce, no routine manual bump within a major
  version) compares the upstream base name/digest against the
  `org.opencontainers.image.base.digest` label of the published GHCR
  image and dispatches a rebuild on drift (or at 14 days of age; the
  `cuda` flavor additionally waits for the akmods kernel gate). The
  owner only watches failed/stuck `check-updates` runs (4h backoff
  after a failed build) and acts on the major-version checklist below.

What local validation does **not** cover: a real image build (module
execution, RPM transaction resolution/downloads, akmods and initramfs
generation, chunking, signing and publishing) and runtime behaviour on
a booted host. `bluebuild validate` checks the recipe schema only.

### Fedora 45 → 46 migration checklist (KIN-02)

**Review trigger:** Fedora 45 EOL is 2027-12-08 (see `SECURITY.md`).
Marker for the temporal trigger is this section: **review by
2027-06-11 (T-180d)** — the repo owner opens a migration issue then;
no new automation is added by this checklist. Do not bump anything
before that review unless the EOL date moves.

**Snapshot of `45` touchpoints (2026-12-13, before this checklist):**
`grep -E '\b45\b'` over tracked files = 14 lines in 8 files (5 of them
literal `:45`). Functional points to change 45 → 46: `image-version`
in both recipes (`recipes/recipe-amd.yml:7`, `recipes/recipe-cuda.yml:7`),
the `kinoite:45` base references in `README.md:18-19`, and the stock
rollback commands in `README.md:75` and `docs/POST_INSTALL.md:161`.
Doc/comment mentions to update in the same pass: `README.md:10`,
`README.md:26` (diagram label), `PROJECTS.md:40`, `PROJECTS.md:58`,
`SECURITY.md:12`, and the comment in
`files/base/usr/lib/sysctl.d/90-memory.conf:6`. False positives, do
not touch: `timeout-minutes: 45` in `.github/workflows/build.yml:65`,
and the illustrative `repo@sha256:...:45` / "such as 45" mentions added
after the snapshot by the base-image pin guard (`PROJECTS.md:41`,
`scripts/lib/audit-checks.sh`). Re-run the grep before acting on this
checklist: only the points above (and any new `image-version: 45`) are
migration targets.

**Assumptions to revalidate on F46 before switching:**

- ROCm on RX 6600 XT: `HSA_OVERRIDE_GFX_VERSION=10.3.0`
  (`gfx1032` → `gfx1030`) in `files/rocm/usr/lib/environment.d/60-rocm.conf`
  and the CDI spec in `files/rocm/etc/cdi/amdgpu.yaml` — confirm the
  override is still needed and still accepted.
- Display stack: `simpledrm` + `kmscon` on `kinoite-amd`, and
  `initcall_blacklist=simpledrm_platform_driver_init` on
  `kinoite-cuda` (`00-bluebuild-nvidia-kargs.toml`) — confirm F46
  still needs both sides of this split.
- KWin script: `KWin.PlacementArea` in
  `files/desktop/usr/share/kwin/scripts/kinoite-window-center/contents/code/main.js`
  — confirm the API still exists in the F46 Plasma version.

**Procedure:** bump `image-version` in both recipes, wait for the
matching `main-46` akmods image (the `cuda` flavor stays gated by
`check-updates.yml` until kernels align), dispatch a build, then
`bootc switch --enforce-container-sigpolicy` to the new major.

**Post-switch regression checklist:**

- [ ] Boot: both flavors boot; `kinoite-cuda` keeps NVIDIA headless
      (no DRM render node on the RTX 3080 Ti).
- [ ] GPU: AMD display/Wayland works; NVIDIA seen by `nvidia-smi`
      for CUDA only.
- [ ] CDI: ROCm container sees the AMD GPU (`/dev/kfd`, render node)
      and the NVIDIA CDI spec regenerates
      (`nvidia-cdi-refresh`).
- [ ] Timers: `bootc-fetch-apply-updates.timer` and both Flatpak
      update timers (`flatpak-system-update.timer`,
      `flatpak-user-update.timer`) fire on schedule.
- [ ] Update notice: with a deployment staged, the active desktop session
      shows one "Atualização do sistema pronta" notification per image
      digest, without any automatic reboot.

Convention: `README.md`/`SECURITY.md` in English; `PROJECTS.md` and
`docs/POST_INSTALL.md` in pt-BR; code/CI/assets in English.

## License

Licensed under [Apache License 2.0](LICENSE).
