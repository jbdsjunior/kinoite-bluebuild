# Fedora Kinoite Custom (BlueBuild)

![Status-Updates](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/check-updates.yml/badge.svg)
![Status-Build](https://github.com/jbdsjunior/kinoite-bluebuild/actions/workflows/build.yml/badge.svg)

Immutable OCI image based on **Fedora Kinoite 45 (KDE Plasma 6 / Wayland)**, built with BlueBuild for AMD workstations, virtualization (KVM), containerized ROCm/HIP AI inference, and DevSecOps workloads. Hardware baseline and architecture invariants live in [`PROJECTS.md`](PROJECTS.md); this file is only an entry point.

## Variants

- `kinoite-amd` — published at `ghcr.io/jbdsjunior/kinoite-amd:latest`. AMD-only systems.
- `kinoite-cuda` — published at `ghcr.io/jbdsjunior/kinoite-cuda:latest`. AMD display plus headless NVIDIA compute (CUDA/akmods).

A LUKS2-encrypted installation is required for TPM2 unlock.

## Quick start

Deployment is a two-stage transition from stock Fedora Kinoite: an initial `bootc switch` to the custom image (which provisions the embedded Cosign keys and signature policy), a reboot, then a second switch with `--enforce-container-sigpolicy` to lock updates to verified signatures. Exact commands, MOK enrollment (CUDA flavor), TPM2 unlock, Rclone, rollback, and GRUB/root passwords are in [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md), the operational runbook.

## Builds

Builds run manually (`workflow_dispatch` of `build.yml`: `all`, `amd`, or `cuda`) or are dispatched by `check-updates.yml` when the upstream base digest changes. Details (permissions, backoff, akmods gate) are cataloged in the CI/CD section of [`PROJECTS.md`](PROJECTS.md).

## Documentation

- [`PROJECTS.md`](PROJECTS.md) — complete catalog of architecture, hardware, per-file directives, and invariants (SSOT).
- [`docs/POST_INSTALL.md`](docs/POST_INSTALL.md) — operational post-install guide (pt-BR).
- [`SECURITY.md`](SECURITY.md) — Cosign verification, workflow permissions, and vulnerability reporting.
- [`cosign.pub`](cosign.pub) — public verification key (the signing key lives in `SIGNING_SECRET`).

Convention: `README.md`/`SECURITY.md` in English; `PROJECTS.md` and `docs/POST_INSTALL.md` in pt-BR; code/CI/assets in English.

## License

Licensed under [Apache License 2.0](LICENSE).
