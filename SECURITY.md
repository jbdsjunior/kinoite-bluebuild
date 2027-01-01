# Security Policy

## Supported Images and Releases

This project builds customized Fedora Kinoite container images using BlueBuild. Security updates are tracked automatically via 2-hourly upstream base image checks and applied through triggered or manual image builds.

| Variant              | Reference target                        | Supported |
| :------------------- | :-------------------------------------- | :-------: |
| `kinoite-amd:latest` | `ghcr.io/jbdsjunior/kinoite-amd:latest` | Yes |
| `kinoite-nvidia:latest` | `ghcr.io/jbdsjunior/kinoite-nvidia:latest` | Yes |

Fedora 45 reaches end-of-life on 2027-12-08; `image-version: latest` floats with upstream in all recipes under `recipes/`, so supported releases follow the float until EOL.

## Image Verification and Integrity

All container images produced by this project are cryptographically signed using **Cosign**.
You can verify the image authenticity before rebasing or switching:

```bash
cosign verify --key cosign.pub ghcr.io/jbdsjunior/kinoite-amd:latest
cosign verify --key cosign.pub ghcr.io/jbdsjunior/kinoite-nvidia:latest
```

## Supply Chain and Secret Governance

- **Zero Credentials in Code:** Secrets, OAuth tokens, SSH keys, and VPN profiles (WireGuard `wg*.conf`/`wireguard/`, OpenVPN `*.ovpn`, NetworkManager `*.nmconnection`) are excluded via `.gitignore`; review diffs before committing (no secret-scanning automation is configured).
- **Pinned Build Inputs:** the BlueBuild CLI is pinned to `v0.9.45` with SLSA verification, and official modules to major tags (`@v1`; `default-flatpaks@v2`). Chunkah is temporarily disabled while the runner storage ACL leak is fixed.
- **Least-Privilege Workflow Tokens:** each workflow declares the minimum scope it needs and third-party actions are pinned to commit SHAs:

  | Workflow | `contents` | `packages` | `actions` |
  | :--- | :---: | :---: | :---: |
  | `build.yml` | read | write | – |
  | `check-updates.yml` | read | read | write |
  | `cleanup.yml` | read | write | write |

  `packages: write` is required to publish signed images to GHCR (build) and delete old versions (cleanup); `actions: write` dispatches/deletes workflow runs.
- **Public Keys Only:** Only public certificates/keys (`cosign.pub`, `overlays/x570/usr/share/it87/mok.der`) are tracked; private keys stay in the `SIGNING_SECRET` and `IT87_MOK_KEY` repository secrets, with `IT87_MOK_KEY` injected as a build-time env secret rather than a workspace file.
- **External RPM Repositories:** Terra and Tailscale are consumed with `gpgcheck=1` (RPM signatures are enforced) but `repo_gpgcheck=0`, to avoid transient CDN failures on `repomd.xml.asc`. Residual risk: repository metadata itself is unsigned, so a compromised or replayed metadata stream could attempt a downgrade/replay of otherwise validly signed packages.

## Accepted Residual Risks

- **DNS validation:** `systemd-resolved` uses `DNSOverTLS=opportunistic` and `DNSSEC=no` because Control D adblocking returns synthetic answers and Tailscale MagicDNS disables DoT on its per-link DNS inside the WireGuard tunnel. An active on-path attacker can downgrade DoT to plaintext or spoof unauthenticated responses; protect services with TLS/HTTPS rather than relying on DNS authenticity.
- **Trusted tailnet traffic:** the `firewalld` `tailscale` zone targets `ACCEPT` on `tailscale0`, so host exposure to other tailnet nodes is controlled by Tailscale ACLs; keep them least-privilege.
- **Passwordless admin helpers:** `wheel` can run the exact-argument `bootc upgrade`/`bootc status` sudoers entries without a password, and active local `wheel` sessions can manage libvirt without a polkit prompt. A compromised admin desktop session is effectively root; lock the session.
- **Browser Flatpak overrides:** Brave and Chrome receive `host-os:ro` overrides so they can read the browser flags from `/run/host/usr/share/workstation/browsers/chromium-flags.conf`; `host-os:ro` mounts host `/usr`, `/bin`, `/sbin`, `/lib*`, and `/etc` read-only under `/run/host` (root-only files stay protected by UNIX permissions, and home remains restricted).
- **Hardware and Secure Boot relaxations:** `acpi_enforce_resources=lax` is required by the X570 SMBus RGB workaround, and the shared Universal Blue MOK certificate (`akmods-ublue.der`) trusts any module signed by that key. Both widen the trust boundary for the reference hardware/NVIDIA flavor.

## Certificate lifetimes and rotation

- **Project MOK (`overlays/x570/usr/share/it87/mok.der`, `CN=kinoite-it87`):** self-signed RSA-2048/SHA-256 leaf with the Code Signing EKU, generated with a 3650-day (~10 year) lifetime (2026-12-31 to 2036-12-28). The long lifetime is intentional: rotating a MOK needs physical presence at boot (`mokutil --import`, the MOK Manager password and a reboot) plus updating the `IT87_MOK_KEY` Actions secret.
- **Expiry is a rotation signal, not a boot gate:** UEFI Secure Boot and the Linux module loader do not treat an already-enrolled MOK's `NotAfter` as a hard cutoff for module signatures; the date exists to plan rotation. `update-upstream.yml` warns 180 days before the it87 certificate expires.
- **akmods MOK (`akmods-ublue.der`):** the Universal Blue-owned RSA-4096 certificate (2024 to 2124) that validates the NVIDIA/akmods modules. Do not regenerate or replace it: it must match the upstream key that signs the modules and the MOK already enrolled on the host. Update the bundled copy only when Universal Blue ships a new one.
- **Cosign image key (`cosign.pub` / `SIGNING_SECRET`):** an asymmetric key pair rather than an X.509 certificate, so it has no validity period. Rotating it is a trust-policy change (update `cosign.pub`, the bootc signature policy and the secret together), not a date-based rotation.
- **it87 rotation runbook:** generate a new RSA-2048/SHA-256 key with `-days 3650` (or longer), store the private key as `IT87_MOK_KEY`, commit the new public DER to `overlays/x570/usr/share/it87/mok.der`, run `sudo it87-mok-enroll` (or `mokutil --import`) and complete enrollment at reboot; keep the previous MOK enrolled until images signed by the new key are deployed.

## Reporting a Vulnerability

If you discover a security vulnerability or misconfiguration within this repository:

1. **Do not open a public issue.**
2. Please submit a private advisory through GitHub's [Security Advisories](https://github.com/jbdsjunior/kinoite-bluebuild/security/advisories/new).
3. Include detailed steps to reproduce the issue and any potential impact.

Security reports will be reviewed promptly, and fixes will be rolled out via automated rebuilds and signed image deployments.
