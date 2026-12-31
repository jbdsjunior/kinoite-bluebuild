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
| `kinoite-amd`  | `quay.io/fedora/fedora-kinoite` | `ghcr.io/jbdsjunior/kinoite-amd:latest`  | AMD Ryzen 9 5950X + Radeon RX 6600 XT + 64 GB DDR4                   |
| `kinoite-nvidia` | `quay.io/fedora/fedora-kinoite` | `ghcr.io/jbdsjunior/kinoite-nvidia:latest` | AMD primary display (RX 6600 XT) + NVIDIA compute/offload (RTX 3080 Ti) + 64 GB DDR4 |

> [!WARNING]
> This profile is calibrated for workstations with **64 GB RAM** (32 GB ZRAM `zstd` swap, Btrfs NoCOW rules, and Zen 3/RDNA2 workstation). A LUKS2-encrypted installation is required for TPM2 unlock. See [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md).

---

## Quick Start

The deployment uses a two-stage transition: the initial switch bootstraps the system and provisions the Cosign public keys embedded in the custom image; the post-boot switch locks signature verification (`--enforce-container-sigpolicy`) for all subsequent updates.

### 1) Initial Switch (From Stock Fedora Kinoite)

Before the first switch, verify the published image signature with `cosign verify --key cosign.pub` from a trusted machine/container (see [`SECURITY.md`](SECURITY.md)); the first boot only provisions the in-image policy.

```bash
# AMD-only variant (default)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest

# NVIDIA variant (AMD primary display, NVIDIA compute/offload)
sudo bootc switch ghcr.io/jbdsjunior/kinoite-nvidia:latest

systemctl reboot
```

### 2) Enforce Cryptographic Signature Verification (Post-Boot)

After booting into the custom image, lock updates to verified Cosign signatures:

```bash
# AMD-only variant
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest

# NVIDIA variant (AMD primary display, NVIDIA compute/offload)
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

Convention: `README.md`/`SECURITY.md` and code/CI/assets in English; `docs/POST_INSTALL.md` in pt-BR.

## License

Licensed under [Apache License 2.0](LICENSE).
