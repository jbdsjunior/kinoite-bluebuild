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
| `kinoite-amd`  | `ghcr.io/ublue-os/kinoite-main` | `ghcr.io/jbdsjunior/kinoite-amd:latest`  | AMD Ryzen 9 5950X + Radeon RX 6600 XT + 64 GB DDR4                   |
| `kinoite-cuda` | `ghcr.io/ublue-os/kinoite-main` | `ghcr.io/jbdsjunior/kinoite-cuda:latest` | AMD display (RDNA2) + NVIDIA compute (CUDA/akmods) + 64 GB DDR4      |
| `kinoite-nvidia` | `ghcr.io/ublue-os/kinoite-main` | `ghcr.io/jbdsjunior/kinoite-nvidia:latest` | NVIDIA display (test flavor, no headless isolation) + AMD secondary + 64 GB DDR4 |

> [!WARNING]
> This profile is calibrated for workstations with **64 GB RAM** (32 GB ZRAM `zstd` swap, Btrfs NoCOW rules, and Zen 3/RDNA2 workstation). A LUKS2-encrypted installation is required for TPM2 unlock. See [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md).

---

## Quick Start

The deployment uses a two-stage transition: the initial switch bootstraps the system and provisions the Cosign public keys embedded in the custom image; the post-boot switch locks signature verification (`--enforce-container-sigpolicy`) for all subsequent updates.

### 1) Initial Switch (From Stock Fedora Kinoite)

```bash
# AMD-only variant (default)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest

# CUDA variant (AMD display + headless NVIDIA compute)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-cuda:latest

# NVIDIA variant (test: NVIDIA primary display, AMD secondary, no headless isolation)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-nvidia:latest

systemctl reboot
```

### 2) Enforce Cryptographic Signature Verification (Post-Boot)

After booting into the custom image, lock updates to verified Cosign signatures:

```bash
# AMD-only variant
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest

# CUDA variant
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-cuda:latest

# NVIDIA variant (test flavor)
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-nvidia:latest
```

### 3) Post-installation & Maintenance

Full operational guide (partitioning, TPM 2.0 PCR 7+14 unlock with optional PIN, Rclone FUSE, and recovery): [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md).

---

## Rollback and Recovery

```bash
# Atomic rollback to previous deployment
sudo bootc rollback

# Revert to upstream stock Fedora Kinoite (same release train as this image)
sudo bootc switch quay.io/fedora/fedora-kinoite:latest
```

---

## Repository Structure

| Path | Purpose |
| :--- | :--- |
| [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md) | Operational post-install guide (TPM 2.0, Rclone FUSE, recovery) |
| [`SECURITY.md`](SECURITY.md) | Cosign signature verification policy, workflow permissions and vulnerability reporting |
| [`cosign.pub`](cosign.pub) | Public Cosign verification key (the signing key lives in `SIGNING_SECRET`) |
| [`recipes/`](recipes/) | Declarative BlueBuild OCI recipes (`recipe-amd.yml`, `recipe-cuda.yml`, `recipe-nvidia.yml`, `modules/*.yml`) |
| [`files/base/`](files/base/) | Core system overlays (sysctl, tmpfiles, systemd, udev, ZRAM, security, boot/kargs) and utilities (`kinoite-setup-tpm`, `kinoite-grub-menu`) |
| [`files/desktop/`](files/desktop/) | Desktop overlays (KDE Plasma vendor defaults, fonts, Konsole, Flatpak timers) |
| [`files/shell/`](files/shell/) | Shell & CLI overlays (`profile.d` prompt/aliases, Starship, Fastfetch, Topgrade) |
| [`files/rclone/`](files/rclone/) | Cloud storage overlays (Rclone user service and Google Drive / OneDrive profiles) |
| [`files/virt/`](files/virt/) | Virtualization overlays (KVM/libvirt polkit rule and user VM Btrfs NoCOW) |
| [`files/rocm/`](files/rocm/) | AMD ROCm/HIP compute overlays (CDI `amdgpu.yaml`, `HSA_OVERRIDE_GFX_VERSION`) |
| [`files/tailscale/`](files/tailscale/) | Tailscale mesh VPN overlays (`firewalld` trusted zone for `tailscale0`) |
| [`files/nvidia/`](files/nvidia/) | CUDA-flavor headless NVIDIA isolation guards (DRM blacklist, Mesa-first EGL vendor file in `/usr/share`) |
| [`files/amd-cleanup/`](files/amd-cleanup/) | AMD-only cleanup of `$HOME` residue left by the NVIDIA flavors (`~/.nv`) |
| [`files/nvidia-common/`](files/nvidia-common/) | NVIDIA support shared by both NVIDIA flavors (MOK certificate, power limits, CUDA cache/NoCOW) |
| [`files/nvidia-display/`](files/nvidia-display/) | NVIDIA test-flavor display delta (DRM modeset kargs, initramfs NVIDIA drivers) |
| [`files/dnf/`](files/dnf/) | External repository definitions (Tailscale, Terra) |
| [`.github/workflows/`](.github/workflows/) | Image build (manual/upstream-triggered), scheduled freshness check (every 2h) and registry cleanup |

## Builds

Image builds run manually (`workflow_dispatch` of `build.yml`, pick `all`, `amd`,
`cuda` or `nvidia`) or are dispatched every 2 hours by `check-updates.yml` for each
recipe whose upstream base digest differs from the last successful published
image (with a duplicate-run guard; a failed build leaves the image stale and is
retried on the next check; `cuda` and `nvidia` wait until the akmods kernel matches
the base kernel). Every recipe ends with `bootc container lint` at build time.

Convention: `README.md`/`SECURITY.md` and code/CI/assets in English; `docs/POST_INSTALL.md` in pt-BR.

## License

Licensed under [Apache License 2.0](LICENSE).
