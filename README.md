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

## Immutable Configuration Strategy

This image follows an immutable-first layout aligned with **bootc**, **BlueBuild**, and the **UAPI.6 Configuration Files Specification** (stateless / hermetic-`/usr`):

- **`/usr/lib/` and `/usr/share/` (immutable vendor tree):** preferred target for all subsystems that support vendor defaults (systemd, udev, sysctl, `environment.d`, `tmpfiles.d`, `user-tmpfiles.d`, `bootc`, `bootupd`, Polkit, WirePlumber, KDE defaults, Konsole, KWin, Starship, Fastfetch, Topgrade). Updates replace these atomically without local drift.
- **`/run/` (ephemeral runtime overrides):** used via `tmpfiles.d` (`L+`) when a subsystem needs volatile registration or precedence over `TuneD` (such as `/run/sysctl.d/` and `/run/cdi/`), keeping `/etc/` clean.
- **`/etc/` (build-time exceptions only):** kept strictly for subsystems without a `/usr/` search path on Fedora (`sudoers.d`, `sensors.d`, `pki/akmods/certs`) and build-time relative symlinks required by upstream readers (`fonts/conf.d`, `profile.d`, `brave/policies`). This follows bootc overlay guidance (never write to `/usr/etc/` at build time) while minimizing `bootc` 3-way merge surface.
- **No runtime `/etc/` mutations:** `tmpfiles.d` never writes content or permissions (`z`) into `/etc/` at boot.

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
| [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md) | Operational post-install guide (TPM 2.0, Rclone FUSE, diagnostics, recovery) |
| [`SECURITY.md`](SECURITY.md) | Cosign signature verification policy, workflow permissions and vulnerability reporting |
| [`cosign.pub`](cosign.pub) | Public Cosign verification key (the signing key lives in `SIGNING_SECRET`) |
| [`recipes/`](recipes/) | Declarative BlueBuild OCI recipes (`recipe-amd.yml`, `recipe-nvidia.yml`, `modules/*.yml`) |
| [`overlays/`](overlays/) | Per-domain rootfs configuration trees copied with native `COPY` layers for fast incremental rebuilds |
| [`overlays/base/`](overlays/base/) | Portable core system overlays (sysctl, tmpfiles, systemd, udev, ZRAM, security, boot/kargs) and utilities (`luks-tpm-setup`, `bootupd-grub-menu`) |
| [`overlays/hardware-x570/`](overlays/hardware-x570/) | Optional Gigabyte X570 workstation overrides (signed out-of-tree it87 driver for IT8688E/IT8792E, SMBus karg, ACPI thermal workaround, ENE RAM RGB off) |
| [`overlays/desktop/`](overlays/desktop/) | Desktop overlays (KDE Plasma vendor defaults, fonts, Konsole, browser flags/policies, Flatpak timers) |
| [`overlays/shell/`](overlays/shell/) | Shell & CLI overlays (`/usr/share/workstation/profile.d/` with build-time symlinks in `/etc/profile.d/`, Starship, Fastfetch, Topgrade) |
| [`overlays/rclone/`](overlays/rclone/) | Cloud storage overlays (Rclone user service and Google Drive / OneDrive profiles) |
| [`overlays/virt/`](overlays/virt/) | Virtualization overlays (KVM/libvirt polkit rule and user VM Btrfs NoCOW) |
| [`overlays/rocm/`](overlays/rocm/) | AMD ROCm/HIP compute overlays (immutable CDI `amdgpu.yaml` linked into `/run/cdi/`, `HSA_OVERRIDE_GFX_VERSION`) |
| [`overlays/tailscale/`](overlays/tailscale/) | Tailscale mesh VPN overlays (`firewalld` trusted zone for `tailscale0`) |
| [`overlays/nvidia/`](overlays/nvidia/) | NVIDIA overlays (MOK certificate, power limits, persistent GPU RGB off and CUDA cache/NoCOW) |
| [`files/dnf/`](files/dnf/) | Stable BlueBuild staging for external repository definitions (Tailscale, Terra; never copied as an overlay) |
| [`.github/workflows/`](.github/workflows/) | Image build (push/manual/upstream-triggered), scheduled freshness check (every 2h) and registry cleanup |

## Builds

Image builds run manually (`workflow_dispatch` of `build.yml`, pick `all`, `amd`
or `nvidia`), on `push` to `main` when image inputs change (`overlays/`,
`files/`, `recipes/` or `cosign.pub`; only affected flavors are built), or are
dispatched every 2 hours by `check-updates.yml` for each recipe whose upstream
base digest differs from the last successful published image (with a
duplicate-run guard; a failed build leaves the image stale and is retried on
the next check; `nvidia` waits until the akmods kernel matches the base
kernel). BlueBuild registry layer cache and zstd compression keep config-only
changes small: overlay edits rebuild only trailing `COPY` layers instead of
RPM/akmods/initramfs layers. Chunkah rechunking (pinned to `v0.7.1`, up to
128 content-based layers) keeps `bootc` upgrades small; warm-cache builds
typically finish in 12-14 minutes, while cold or base-update builds can
exceed 15 minutes. SBOM generation is not part of the build workflow; image
signing, published-image verification and provenance attestation remain.
Official BlueBuild modules are major-pinned (`@v1`; `default-flatpaks@v2`).
Every recipe ends with `bootc container lint` at build time.

Convention: `README.md`/`SECURITY.md` and code/CI/assets in English; `docs/POST_INSTALL.md` in pt-BR.

## License

Licensed under [Apache License 2.0](LICENSE).
