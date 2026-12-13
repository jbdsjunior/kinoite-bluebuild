<div align="center">

![Status-Updates](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/check-updates.yml/badge.svg)
![Status-Build](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/build.yml/badge.svg)
![Status-Validate](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/validate.yml/badge.svg)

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
    U[Upstream Kinoite:45] -->|hourly: digest + kernel + 14d age| C[check-updates.yml]
    C -->|dispatch| B[build.yml: BlueBuild + Cosign/SLSA]
    B --> G[GHCR :latest]
    G -->|bootc switch --enforce| M[Machine: bootc + Flatpak timers]
    V[validate.yml on push/PR] -.-> B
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
| [`recipes/`](recipes/) | Declarative BlueBuild OCI recipes (`recipe-amd.yml`, `recipe-cuda.yml`, `modules/*.yml` — 11 modules) |
| [`files/base/`](files/base/) | Core system overlays (sysctl, tmpfiles, systemd, udev, ZRAM, security) and `kinoite-setup-tpm` |
| [`files/desktop/`](files/desktop/) | Desktop overlays (KDE Plasma KWin placement, fonts, Konsole, Flatpak timers) |
| [`files/shell/`](files/shell/) | Shell & CLI overlays (`profile.d` prompt/aliases, Starship, Fastfetch, Topgrade) |
| [`files/rclone/`](files/rclone/) | Cloud storage overlays (Rclone user service and Google Drive / OneDrive profiles) |
| [`files/virt/`](files/virt/) | Virtualization overlays (KVM/libvirt polkit rule and user VM Btrfs NoCOW) |
| [`files/rocm/`](files/rocm/) | AMD ROCm/HIP compute overlays (CDI `amdgpu.yaml`, `HSA_OVERRIDE_GFX_VERSION`) |
| [`files/tailscale/`](files/tailscale/) | Tailscale mesh VPN overlays (`firewalld` trusted zone for `tailscale0`) |
| [`files/nvidia/`](files/nvidia/) | CUDA-flavor NVIDIA overlays (MOK certificate, headless compute isolation guards, and CUDA NoCOW cache) |
| [`files/dnf/`](files/dnf/) | External repository definitions (Tailscale, Terra) |
| [`.github/workflows/`](.github/workflows/) | Image build (manual/upstream-triggered), scheduled freshness check (every 1h), push/PR validation (`validate.yml`) and registry cleanup |

## Builds

Image builds run manually (`workflow_dispatch` of `build.yml`, pick `all`, `amd`
or `cuda`) or are dispatched by `check-updates.yml`. Every hour the check
compares the base image name/digest labels published to GHCR against the
recipes, forces a rebuild when the published image is older than 14 days, and
holds the `cuda` flavor until the akmods kernel (`ostree.linux`) matches the
base kernel. Pushes/PRs run `validate.yml` (syntax, recipe references, systemd
units, BlueBuild schema) without publishing.

Local validation (requires the BlueBuild CLI, e.g. extracted from
`ghcr.io/blue-build/cli:v0.9.42-installer`):

```bash
bluebuild validate recipes/recipe-amd.yml
bluebuild validate recipes/recipe-cuda.yml
```

Major-version upgrade (e.g. Fedora 45 → 46): bump `image-version` in both
recipes, wait for the matching `main-46` akmods image, dispatch a build, then
`bootc switch --enforce-container-sigpolicy` to the new major.

Convention: `README.md`/`SECURITY.md` in English; `PROJECTS.md` and
`docs/POST_INSTALL.md` in pt-BR; code/CI/assets in English.

## License

Licensed under [Apache License 2.0](LICENSE).
