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
- **Pinned Build Inputs:** the BlueBuild CLI is pinned to `v0.9.44` with SLSA verification, Chunkah to `v0.7.1` (CLI default floats on `latest`), and official modules to major tags (`@v1`; `default-flatpaks@v2`).
- **Build Integrity and Provenance:** `build.yml` verifies the published image with Cosign, checks base labels and attests SLSA build provenance (`actions/attest-build-provenance`); Chunkah content-based rechunking is enabled for small `bootc` updates, while SBOM generation is not part of the build workflow. `validate.yml` runs `actionlint`, `zizmor`, `shellcheck`, config/pin checks and `bluebuild validate`; `security-scan.yml` runs pinned Trivy scans with issue reporting.
- **Signing Keys:** Cosign image signing uses an EC P-256 key; `cosign.pub` SHA-256 fingerprint `2fc94688bfd1d54c974a785f56f797aabf63435555e72bfcd61cd615f5fefb9a` (private key only in `SIGNING_SECRET`). The kernel-module MOK is `CN=kinoite-it87`, DER SHA-256 `dc4329bc52879df30aca3b091f313da809c30fe18c3c917f1591fb2f9e4d0e78`, valid until 2036-12-28 (private key only in `IT87_MOK_KEY`; CI fails if less than 180 days remain). Rotate by enrolling/distributing the new public key before switching build inputs, keeping both keys trusted during the overlap.
- **Automation:** Renovate and `check-pins.yml` track pinned upstreams, `notify-failures.yml` opens a single issue per failing workflow, and `scorecard.yml` publishes OpenSSF Scorecard results. Enable branch protection on `main` requiring `Validate repository` and the two image build jobs before merge; signed Git commits/tags are recommended for the owner.
- **Least-Privilege Workflow Tokens:** each workflow declares the minimum scope it needs and third-party actions are pinned to commit SHAs:

  | Workflow | `contents` | `packages` | `actions` |
  | :--- | :---: | :---: | :---: |
  | `build.yml` | read | write | – |
  | `check-updates.yml` | read | read | write |
  | `cleanup.yml` | – | write | write |

  `packages: write` is required to publish signed images to GHCR (build) and delete old versions (cleanup); `actions: write` dispatches/deletes workflow runs.
- **Public Keys Only:** Only public certificates/keys (`cosign.pub`, `overlays/hardware-x570/usr/share/it87/mok.der`) are tracked; private keys stay only in the `SIGNING_SECRET` and `IT87_MOK_KEY` repository secrets and are removed from the runner workspace immediately after each build.
- **External RPM Repositories:** Terra and Tailscale are consumed with `gpgcheck=1` (RPM signatures are enforced) but `repo_gpgcheck=0`, to avoid transient CDN failures on `repomd.xml.asc`. Residual risk: repository metadata itself is unsigned, so a compromised or replayed metadata stream could attempt a downgrade/replay of otherwise validly signed packages.

## Accepted Residual Risks

- **DNS validation:** `systemd-resolved` uses `DNSOverTLS=opportunistic` and `DNSSEC=no` because Control D adblocking returns synthetic answers and Tailscale MagicDNS disables DoT on its per-link DNS inside the WireGuard tunnel. An active on-path attacker can downgrade DoT to plaintext or spoof unauthenticated responses; protect services with TLS/HTTPS rather than relying on DNS authenticity.
- **Trusted tailnet traffic:** the `firewalld` `tailscale` zone targets `ACCEPT` on `tailscale0`, so host exposure to other tailnet nodes is controlled by Tailscale ACLs; keep them least-privilege.
- **Passwordless admin helpers:** `wheel` can run the exact-argument `bootc upgrade`/`bootc status` sudoers entries without a password, and active local `wheel` sessions can manage libvirt without a polkit prompt. A compromised admin desktop session is effectively root; lock the session.
- **Browser Flatpak overrides:** Brave and Chrome receive `host-os:ro` overrides so they can read the browser flags from `/run/host/usr/share/workstation/browsers/chromium-flags.conf`; `host-os:ro` mounts host `/usr`, `/bin`, `/sbin`, `/lib*`, and `/etc` read-only under `/run/host` (root-only files stay protected by UNIX permissions, and home remains restricted).
- **Hardware and Secure Boot relaxations:** `acpi_enforce_resources=lax` is required by the X570 SMBus RGB workaround, and the shared Universal Blue MOK certificate (`akmods-ublue.der`) trusts any module signed by that key. Both widen the trust boundary for the reference hardware/NVIDIA flavor.
- **No per-build SBOM attestation:** SBOM generation and signing were removed from `build.yml` to keep image builds fast; provenance attestations and the weekly Trivy scan remain. Reintroduce SBOM as an asynchronous post-build workflow if supply-chain consumers require it.

## Reporting a Vulnerability

If you discover a security vulnerability or misconfiguration within this repository:

1. **Do not open a public issue.**
2. Please submit a private advisory through GitHub's [Security Advisories](https://github.com/jbdsjunior/kinoite-bluebuild/security/advisories/new).
3. Include detailed steps to reproduce the issue and any potential impact.

Security reports will be reviewed promptly, and fixes will be rolled out via automated rebuilds and signed image deployments.
