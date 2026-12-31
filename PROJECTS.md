# Diretrizes Lineares do Projeto (kinoite-bluebuild)

## Arquitetura Geral e Hardware

- O projeto é modular, declarativo e organizado em camadas BlueBuild sobre Fedora Kinoite gerenciado via Bootc.
- Configurações imutáveis vão em `/usr/lib/`, `/usr/share/` ou `/run/` (via `tmpfiles.d` `L+`), seguindo a especificação UAPI.6 (stateless/hermetic-`/usr`) e evitando conflitos de *3-way merge* do `bootc` em upgrades.
- Nunca escrever em `/usr/etc/` no build (o `bootc`/`ostree` gerencia essa camada) nem mutar `/etc/` em runtime; subsistemas sem busca em `/usr/` usam `overlays/<domain>/etc/` no build.
- O flavor `kinoite-amd` atende sistemas 100% AMD sem nenhum arquivo, driver ou karg NVIDIA.
- O flavor `kinoite-nvidia` usa a mesma base comum com a AMD como GPU primária de display e a NVIDIA dedicada a CUDA/offload (`nvidia-open`, sem bloquear `nvidia-drm`).
- A estação de referência usa Ryzen 9 5950X, placa Gigabyte X570 AORUS PRO WIFI em UEFI com Secure Boot e fTPM 2.0, 64 GB DDR4 e 32 GB ZRAM zstd.
- No `kinoite-amd`, a GPU primária é a AMD Radeon RX 6600 XT (`amdgpu`), dedicada a display Wayland, KDE Plasma, Vulkan/VA-API e VMs.
- No `kinoite-nvidia`, a GPU primária de display é a AMD Radeon RX 6600 XT (`amdgpu`), e a NVIDIA RTX 3080 Ti (`nvidia`) fica disponível para CUDA/PyTorch/LLMs locais e offload.
- O armazenamento usa NVMe PCIe Gen4 de 1 TB em Btrfs e discos auxiliares de 1 TB; a rede usa Intel I211 GbE e Intel Wi-Fi 6E AX210.
- Os periféricos USB homologados são receptores VXE/Compx (`3554`), headset MCHOSE X9 (`3837`), teclado BY Tech (`258a`), LED ITE (`048d`), mouse Xenta/Beken (`1d57`) e dispositivos Android ADB/Fastboot (`18d1`, `2a70`, `22d9`, `04e8`, `22b8`, `2717`, `05c6`, `0e8d`).

## Estrutura do Repositório e Documentação

- `recipes/` reúne os manifestos (`recipe-*.yml`) e `recipes/modules/` os módulos; `nvidia-akmods.yml` e `nvidia-config.yml` são exclusivos da `kinoite-nvidia`.
- `overlays/` contém os trees de configuração separados por domínio e copiados com módulos `copy` (camadas OCI nativas, sem o bind-mount de `files/` em cada `RUN`), promovendo cache incremental na mudança de configurações.
- `overlays/base/` contém as configurações fundamentais portáveis do sistema (kernel, ZRAM, rede, segurança, udev, manutenção e utilitários).
- `overlays/hardware-x570/` isola os overrides opcionais da placa Gigabyte X570 AORUS PRO WIFI (driver it87 out-of-tree para IT8688E/IT8792E com MOK estável, karg SMBus, zonas ACPI falsas e RGB off da RAM ENE).
- `overlays/hardware-x570/usr/libexec/it87-build`: compila o driver `frankcrawford/it87` fixado por commit/SHA-256 contra o kernel da imagem e assina com a MOK estável fornecida pelo secret `IT87_MOK_KEY`.
- `overlays/hardware-x570/usr/bin/it87-mok-enroll`: importa `/usr/share/it87/mok.der` via `mokutil` (enrollment único por máquina).
- `overlays/hardware-x570/usr/share/it87/mok.der`: certificado público da MOK estável do projeto (`CN=kinoite-it87`).
- `overlays/hardware-x570/usr/share/doc/it87/README.txt`: instruções de enrollment MOK, desbloqueio TPM sem PIN e verificação.
- `overlays/desktop/` contém as configurações de ambiente desktop KDE Plasma (defaults vendor `/usr/share/kde-settings` e conffiles `/etc`), fontes, Konsole e timers Flatpak.
- `overlays/shell/` contém as configurações de shell, prompt Starship, Fastfetch e wrapper Topgrade.
- `overlays/rclone/` contém as definições de montagem automática em nuvem via Rclone.
- `overlays/virt/` contém as configurações de autorização e Btrfs NoCOW de usuário da pilha de virtualização KVM/Libvirt.
- `overlays/rocm/` contém as configurações da pilha de computação AMD ROCm/HIP (CDI e variáveis de ambiente).
- `overlays/tailscale/` contém a configuração da zona confiável do firewall para a rede mesh Tailscale.
- `overlays/nvidia/` contém os overlays NVIDIA: MOK, power limit, RGB off persistente da GPU e cache CUDA.
- `files/dnf/` contém apenas o staging estável de repositórios RPM do módulo `dnf` (consumido por basename; nunca pousa na imagem como overlay), preservando o cache de `stage-files` nos demais módulos.
- `PROJECTS.md` mantém o catálogo linear completo de arquitetura, hardware, arquivos e invariantes do projeto.
- `README.md` apresenta visão geral, comandos de troca de imagem e estrutura do repositório em inglês.
- `SECURITY.md` documenta a política de verificação Cosign, permissões mínimas do CI/CD e riscos residuais aceitos em inglês.
- `docs/POST_INSTALL.md` documenta o guia pós-instalação de TPM 2.0, Rclone e recuperação em português do Brasil.
- `LICENSE` declara a licença Apache 2.0 do projeto.
- `.gitignore` exclui artefatos locais e temporários mantendo regras, documentação e chaves públicas rastreados.
- `.aiignore` exclui segredos, caches, artefatos locais e suporte de agente dos indexadores; `.ignore` é symlink para `.aiignore`.
- `.containerignore` limita o contexto de build aos insumos da imagem (`overlays/`, `files/`, `cosign.pub`, futuros `modules/`/`containerfiles/`) e exclui `.git`, suporte local, docs e segredos; `.dockerignore` é symlink para `.containerignore`.

## Receitas BlueBuild

- As receitas usam `base-image: quay.io/fedora/fedora-kinoite` e `image-version: latest` (oficial, flutua); installer in-image fixado em `v0.9.44` (`blue-build-tag` = `cli_version`) porque `verify_install` usa a chave do `cli_version` e rotações do tag flutuante quebram.
- O digest da base é resolvido pelo BlueBuild no build (`org.opencontainers.image.base.digest`); nunca adicione `@sha256:` ou tag em `base-image`.
- A ordem das receitas mantém RPM/akmods estáveis primeiro, `initramfs` antes das configurações voláteis e overlays/systemd no fim; o cache de camadas do BlueBuild (`use_cache`) é enviado ao registry para builds incrementais.
- Os módulos oficiais do repositório BlueBuild são fixados pela major tag (`@v1`; `default-flatpaks@v2`); apenas `copy` é embutido no CLI e não usa tag.
- `recipes/recipe-amd.yml`: compila a imagem limpa `kinoite-amd` para sistemas exclusivos AMD.
- `recipes/recipe-nvidia.yml`: compila a imagem `kinoite-nvidia` com a AMD como GPU primária de display e a NVIDIA para CUDA/offload. Registra o label `io.github.jbdsjunior.akmods.fingerprint` para o check-updates detectar atualização do akmods NVIDIA.
- `recipes/modules/common-overlays.yml`: copia com `type: copy` os overlays de domínio compartilhados (`rclone`, `virt`, `rocm`, `tailscale`, `shell`, `base`, `desktop`), do menos ao mais volátil.
- `recipes/modules/common-build-finalize.yml`: aplica `chmod 0440` no sudoers drop-in, executa e remove o helper de permissões e roda `bootc container lint` no fim.
- `recipes/modules/common-fonts.yml`: instala Nerd Fonts (`FiraCode`, `JetBrainsMono`, `NerdFontsSymbolsOnly`) e tipografia do sistema RPM (`rsms-inter-vf-fonts`).
- `recipes/modules/common-debloat.yml`: remove bloatware RPM da base (`firefox`, `plasma-discover-rpm-ostree`, `plasma-discover-notifier`, `kaccounts-fedora`, `kdebugsettings`) via `dnf` (`auto-remove: true`), mantendo `plasma-discover` apenas para Flatpak.
- `recipes/modules/common-multimedia.yml`: habilita `rpmfusion` (`cleanup: true`) e instala `ffmpeg`, `pipewire-codec-aptx` (aptX/aptX-HD), `libheif-freeworld`, plugins GStreamer e aceleração AMD (`mesa-va-drivers-freeworld`, `mesa-libOpenCL`).
- `recipes/modules/common-virt.yml`: instala a pilha KVM/libvirt (`@virtualization`, `gnome-boxes`, excluindo `virt-viewer`).
- `recipes/modules/common-tools.yml`: habilita `tailscale.repo`/`terra.repo` (`cleanup: true`), instala `langpacks-pt_BR`, `i2c-tools` (RGB off), CLI (`topgrade`, `starship`, `fastfetch`, `lm_sensors`, `tailscale`, `rclone`, `distrobox`, `git-credential-libsecret`) e FUSE2.
- `recipes/modules/common-tools.yml`: instala `sysstat` (métricas históricas) e `rasdaemon` (eventos MCE/EDAC/RAS) para diagnóstico de travamentos.
- `recipes/modules/nvidia-akmods.yml`: compila `nvidia-open` (`MULTILIB=0`) antes do `initramfs`, sem embutir configurações de usuário.
- `recipes/modules/nvidia-config.yml`: aplica `overlays/nvidia/` e habilita persistenced, o teto de `250 W`, o RGB off persistente e CDI, sem mascarar `nvidia-powerd`.
- `recipes/modules/common-flatpaks.yml`: declara os Flatpaks de sistema via `default-flatpaks` v2 (`Brave`, `Decibels`, `Showtime`, `Gwenview`, `Calculator`, `Okular`, `DistroShelf`, `MissionCenter`, `Gearlever`).
- `recipes/modules/common-systemd.yml`: habilita timers de update/bootc, `fwupd-refresh`, `btrfs-scrub-home`, `hwmon-snapshot`; serviços `tailscaled`/`tuned`/`bootupd-grub-menu`/`sysstat`/`rasdaemon`.
- `recipes/modules/common-systemd.yml`: mascara `flatpak-add-fedora-repos`, `NetworkManager-wait-online`, `intel_lpmd`, `thermald`, `mcelog` e `grub-boot-success.timer`.
- `recipes/modules/hardware-x570.yml`: copia `overlays/hardware-x570/`, compila/assina o driver `it87` com a MOK estável (`IT87_MOK_KEY`) e habilita `x570-acpitz-disable.service`, `ene-ram-rgb-off.service` e `ene-ram-rgb-off-resume.service` (removível em outras placas-mãe).

## Kernel Arguments e Isolamento NVIDIA

- O módulo BlueBuild `akmods` gera `/usr/lib/bootc/kargs.d/00-bluebuild-nvidia-kargs.toml` com blacklist `nouveau`, `nvidia-drm.modeset=1` e `initcall_blacklist=simpledrm_platform_driver_init`; o bootc aplica via `kargs.d`.
- `overlays/base/usr/lib/bootc/kargs.d/10-quiet-boot.toml`: kargs de boot gráfico silencioso `rd.systemd.show_status=error` e `systemd.show_status=error`, ocultando linhas de status do systemd entre Plymouth e login sem esconder falhas do journal.
- `overlays/base/usr/lib/bootc/kargs.d/30-diagnostics.toml`: karg `efi_pstore.pstore_disable=0` habilita o backend EFI pstore (builtin desabilitado no Fedora) para arquivar oops/panic no próximo boot via `systemd-pstore`.
- `overlays/hardware-x570/usr/lib/bootc/kargs.d/20-smbus.toml`: karg `acpi_enforce_resources=lax` libera o SMBus PIIX4 em conflito ACPI de placas Gigabyte/AORUS, necessário ao RGB off da RAM via ENE SMBus.
- `overlays/nvidia/usr/lib/environment.d/65-nvidia-cuda.conf`: ordena CUDA por `PCI_BUS_ID` e define `CUDA_CACHE_MAXSIZE=2147483648`.
- `overlays/nvidia/usr/share/user-tmpfiles.d/60-nvidia-cuda-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache JIT CUDA de usuário (`~/.nv/ComputeCache`).
- `overlays/nvidia/usr/bin/nvidia-power-limit`: aplica o teto de potência (`250 W` por padrão) via `nvidia-smi -pl` somente se dentro da faixa `[min, max]` da GPU, pulando com `exit 0` em outros modelos.
- `overlays/nvidia/usr/lib/systemd/system/nvidia-power-limit.service`: aplica `250 W` via `nvidia-power-limit` no boot da `kinoite-nvidia` (`ConditionPathExists=/dev/nvidiactl`), sem `NoNewPrivileges` (evita negação SELinux `nnp_transition`).
- `overlays/nvidia/usr/lib/systemd/system/nvidia-power-limit-resume.service`: reaplica `250 W` após suspensão/hibernação (`ExecStop`+`RemainAfterExit`+`StopWhenUnneeded` via `sleep.target`), sem `NoNewPrivileges` e com falha visível.
- `overlays/nvidia/usr/bin/palit-gpu-rgb-off`: localiza o adaptador `NVIDIA i2c adapter 1` da Palit RTX 3080 Ti por IDs PCI/sysfs (sem endereço estático) e grava o modo Off do controlador Palit v2 (`0xE0`/`0x60`; pacote `openrgb` do Fedora sem Palit v2).
- `overlays/nvidia/usr/lib/systemd/system/nvidia-gpu-rgb-off.service`: oneshot no boot (`ConditionPathExists=/dev/nvidiactl`, após `nvidia-persistenced`) que executa o helper e apaga o RGB da GPU.
- `overlays/nvidia/usr/lib/systemd/system/nvidia-gpu-rgb-off-resume.service`: reaplica o RGB off após suspensão/hibernação (`ExecStop`+`RemainAfterExit`+`StopWhenUnneeded` via `sleep.target`, mesmo padrão do power limit).
- `overlays/nvidia/etc/pki/akmods/certs/akmods-ublue.der`: fornece o certificado público MOK para validação dos módulos akmods no Secure Boot.

## Armazenamento, ZRAM, Memória e Segurança

- `overlays/base/usr/lib/tmpfiles.d/60-btrfs-reclaim.conf`: ativa reclaim dinâmico e periódico de chunks Btrfs (`dynamic_reclaim=1`, `periodic_reclaim=1`) evitando `ENOSPC` falso.
- `overlays/base/usr/lib/systemd/zram-generator.conf.d/60-zram.conf`: configura swap ZRAM zstd em 50% da RAM até 32 GB.
- `overlays/base/usr/lib/sysctl.d/90-memory.conf`: ajusta `vm.page-cluster=0` e `vm.swappiness=180` para o swap exclusivo em ZRAM (faixa válida 0–200; doc do kernel recomenda >100 para swap em memória) e `fs.inotify.max_user_instances=8192`.
- `overlays/base/usr/lib/sysctl.d/90-diagnostics.conf`: converte hardlockup do NMI watchdog em panic (`kernel.hardlockup_panic=1`) para o EFI pstore capturar o dump antes do watchdog de hardware.
- `overlays/base/usr/lib/tmpfiles.d/60-sysctl-runtime.conf`: vincula sysctls em `/run/sysctl.d/` (memória, rede e diagnóstico) para prevalecer sobre `TuneD` (`reapply_sysctl=1`) sem poluir `/etc/sysctl.d/`.
- `overlays/base/usr/lib/sysctl.d/90-network.conf`: bloqueia redirects ICMP e seleciona BBR com `fq`; `overlays/base/usr/lib/modules-load.d/60-network-bbr.conf` carrega `tcp_bbr`/`sch_fq` antes do `systemd-sysctl`.
- `overlays/base/usr/lib/systemd/resolved.conf.d/60-dns.conf`: aplica DoT oportunista (Control D `p2`, fallback Cloudflare), `DNSSEC=no` e `MulticastDNS=no` (`avahi-daemon`); `Override local DNS` no tailnet faz `tailscale0` sombrear o servidor global.
- `overlays/tailscale/usr/lib/firewalld/zones/tailscale.xml`: declara zona confiável do firewall para a interface `tailscale0`.
- `files/dnf/tailscale.repo`: configura o repositório oficial da Tailscale com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (mesma justificativa do Terra: evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `files/dnf/terra.repo`: configura o repositório Terra da Fyra Labs com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `overlays/base/usr/lib/bootc/install/20-btrfs-sigpolicy.toml`: define `[install.filesystem.root] type = "btrfs"` e `enforce-container-sigpolicy = true` para instalações Bootc.
- `overlays/base/etc/sudoers.d/60-bootc-nopasswd`: libera ao grupo `%wheel` com `NOPASSWD` apenas `/usr/bin/bootc upgrade`, `/usr/bin/bootc upgrade --quiet` e `/usr/bin/bootc status` (subcomandos como argumentos explícitos, correspondência exata).
- A permissão `0440 root:root` exigida pelo `sudo` em `/etc/sudoers.d/60-bootc-nopasswd` é aplicada em build-time por `recipes/modules/common-build-finalize.yml`, sem `tmpfiles` `z` em runtime (bootc trata mudança de metadata em `/etc` como edição local).

## Serviços, Timers e Manutenção

- Timers de atualização rodam com prioridade ociosa (`Nice=19`, `CPUSchedulingPolicy=idle`, `IOSchedulingClass=idle`), jitter e `nm-online`; units de usuário usam `ConditionUser=!@system`.
- `overlays/base/usr/lib/systemd/system/bootc-fetch-apply-updates.service.d/60-idle.conf`: troca `bootc upgrade --apply` upstream (reboot imediato) por `bootc upgrade --quiet` ocioso; staged para aplicar no próximo boot/desligamento, sem reboot automático.
- `overlays/base/usr/lib/systemd/system/bootc-fetch-apply-updates.timer.d/60-schedule.conf`: agenda busca de updates do SO após 1m do boot e a cada 1h, com delay aleatório de 1m.
- `overlays/base/usr/lib/systemd/system/bootc-fstab-daemon-reload.service`: recarrega o systemd (`daemon-reload`) se `/etc/fstab` estiver mais novo que `/run/systemd/generator`.
- `overlays/base/usr/lib/systemd/system/bootc-update-crypto-policies.service`: regenera `crypto-policies` quando `/etc` precisa de atualização (`ConditionNeedsUpdate=/etc`), ordenado antes de `systemd-confext.service`; `ca-trust` fica com o `atomic-update-ca-trust` upstream.
- `overlays/base/usr/lib/systemd/system/flatpak-nuke-fedora.service`: remove remotes Flatpak residuais `fedora`/`fedora-testing` (inclusive desabilitados, com `--force`) a cada boot, mantendo apenas Flathub e propagando falhas.
- `overlays/base/usr/lib/systemd/system/systemd-remount-fs.service.d/60-composefs.conf`: aplica `ConditionPathIsReadWrite=/` para pular a remontagem em root composefs `ro` (Bugzilla 2348934).
- `overlays/base/usr/lib/systemd/system.conf.d/70-watchdog.conf`: ativa `RuntimeWatchdogSec=60s` no watchdog SP5100 TCO (`/dev/watchdog0`) para reiniciar o host em travamento total.
- `overlays/base/usr/lib/modprobe.d/60-hda-powersave.conf`: mantém codecs HDA ligados no desktop (`power_save=0`, `power_save_controller=N`) evitando pops/cliques e latência de áudio.
- `overlays/base/usr/lib/systemd/system/btrfs-scrub-home.service` e `overlays/base/usr/lib/systemd/system/btrfs-scrub-home.timer`: scrub Btrfs mensal ocioso em `/var/home`.
- `overlays/base/usr/lib/systemd/system/hwmon-snapshot.service` e `overlays/base/usr/lib/systemd/system/hwmon-snapshot.timer`: snapshot `sensors -j` a cada 15 min no journal.
- `overlays/base/usr/lib/systemd/system/smartd.service.d/60-alerts.conf` e `overlays/base/usr/share/workstation/smartmontools/smartd.conf`: preservam `DEVICESCAN`/notificador e adicionam `-u -W 4,55,65` (NVMe e temperatura).
- `overlays/base/usr/lib/NetworkManager/conf.d/60-wifi-powersave-off.conf`: desativa powersave Wi-Fi no desktop (AX210).
- `overlays/desktop/usr/lib/systemd/system/flatpak-system-update.service`: atualiza Flatpaks de sistema e remove runtimes órfãos apenas com rede online.
- `overlays/desktop/usr/lib/systemd/system/flatpak-system-update.timer`: dispara atualização de Flatpaks de sistema após 10m do boot e a cada 6h (sem `Persistent=true`, para o atraso pós-boot valer também após períodos desligado).
- `overlays/desktop/usr/lib/systemd/user/flatpak-user-update.service`: atualiza Flatpaks de usuário e limpa runtimes sem uso apenas com rede online (`ConditionUser=!@system`).
- `overlays/desktop/usr/lib/systemd/user/flatpak-user-update.timer`: dispara atualização de Flatpaks de usuário após 12m do login e a cada 6h (`ConditionUser=!@system`, sem `Persistent=true` para o atraso pós-login valer também após logout).
- `overlays/base/usr/lib/systemd/user/podman.socket.d/60-greeter-guard.conf` e `overlays/base/usr/lib/systemd/user/podman.service.d/60-greeter-guard.conf`: aplicam `ConditionUser=!@system` para ignorar o greeter `plasmalogin`.
- `overlays/base/usr/lib/systemd/user/podman-restart.service.d/60-greeter-guard.conf`, `overlays/base/usr/lib/systemd/user/podman-auto-update.service.d/60-greeter-guard.conf`: `ConditionUser=!@system`.
- `overlays/base/usr/lib/systemd/user/podman-auto-update.timer.d/60-greeter-guard.conf`: aplica `ConditionUser=!@system` ao timer de auto-update do Podman.
- `overlays/base/usr/libexec/normalize-image-permissions`: helper de build que remove ACLs herdadas do runner e restaura modos RPM em `/usr`/`/etc` (falha com ACL ou world-writable residual); executado e removido por `common-build-finalize.yml`.
- `overlays/base/usr/bin/luks-tpm-setup`: vincula partição LUKS2 ao fTPM 2.0 (PCRs 7+14) com suporte a PIN, chave de recuperação e atualização segura de `/etc/crypttab`.
- `overlays/base/usr/bin/bootupd-grub-menu`: instala/atualiza `/boot/grub2/custom.cfg` de forma idempotente, remontando `/boot` rw apenas no namespace privado da unidade.
- `overlays/base/usr/share/workstation/grub-custom.cfg`: drop-in lido pelo `41_custom.cfg` do bootupd que oculta o menu do GRUB com espera invisível de 1s (`Esc`/`F4`/`F8` abre o menu), respeitando `menu_auto_hide=0` e `menu_show_once_timeout`.
- `overlays/base/usr/lib/bootupd/grub2-static/configs.d/12-menu-hidden.cfg`: aplica o menu oculto de 1s em instalações novas/regeneração do `grub.cfg` estático antes do `14_menu_show_once.cfg`.
- `overlays/base/usr/lib/systemd/system/bootupd-grub-menu.service`: oneshot `PrivateMounts=yes` habilitada em `common-systemd.yml` para instalar o `custom.cfg` em instalações existentes a cada boot, sem mascarar falhas do script.
- `overlays/hardware-x570/usr/bin/ene-ram-rgb-off`: localiza adaptadores SMBus PIIX4 por IDs PCI/sysfs e controladores ENE DRAM por assinatura (`0xA0`–`0xAF` e versão `DIMM_LED`/`AUDA`), gravando o modo Off (`mode`/`speed`/`direction` + apply) sem barramento ou endereço estático.
- `overlays/hardware-x570/usr/lib/systemd/system/ene-ram-rgb-off.service`: oneshot no boot (`After=systemd-modules-load.service`) que executa o helper para apagar o RGB da RAM ENE.
- `overlays/hardware-x570/usr/lib/systemd/system/ene-ram-rgb-off-resume.service`: reaplica o RGB off da RAM após suspensão/hibernação (`ExecStop`+`RemainAfterExit`+`StopWhenUnneeded` via `sleep.target`).
- `overlays/hardware-x570/usr/bin/x570-acpitz-disable`: desabilita zonas térmicas ACPI `acpitz` com trip `critical`/`hot` abaixo de 30 °C (PCT0/UAD0 falsas da Gigabyte X570), evitando o desligamento por proteção térmica após retomar de S3.
- `overlays/hardware-x570/usr/lib/systemd/system/x570-acpitz-disable.service`: oneshot de boot habilitada em `hardware-x570.yml` para desarmar as zonas ACPI falsas antes do login/suspensão.

## Desktop KDE, Navegadores e Terminal

- `overlays/desktop/usr/share/fontconfig/conf.avail/64-font-aliases.conf`: define aliases de fontes (`Inter Variable`, `JetBrainsMono Nerd Font`, `FiraCode Nerd Font`); symlink build-time em `overlays/desktop/etc/fonts/conf.d/64-font-aliases.conf`.
- `overlays/desktop/usr/share/kde-settings/kde-profile/default/xdg/kwinrc`: preserva os defaults Wayland do `kde-settings` (`InputMethod`, `VirtualKeyboardEnabled`) e ativa o script KWin `window-center`; `Placement=Centered` é default compilado do KWin.
- `overlays/desktop/usr/share/kwin/scripts/window-center/metadata.json`: registra o manifesto KWin/Script `window-center` para o Plasma 6.
- `overlays/desktop/usr/share/kwin/scripts/window-center/contents/code/main.js`: centraliza janelas normais novas na área útil do monitor (`KWin.PlacementArea`) sem reescrever geometria já centralizada, contornando falhas de posicionamento em Wayland.
- `overlays/desktop/usr/share/kde-settings/kde-profile/default/xdg/kded5rc`: desativa o módulo KDED `browserintegrationflatpakintegrator` (`autoload=false`) lido pelo `kded6`, impedindo criação de `~/.var/app/` de navegadores Flatpak não instalados.
- `overlays/desktop/usr/share/workstation/browsers/chromium-flags.conf`: flags padrão para navegadores Chromium (Wayland nativo, ANGLE/GL, rasterização/zero-copy, decode/encode VA-API AMD e redução de telemetria; Vulkan é incompatível com Ozone Wayland).
- `overlays/desktop/usr/share/workstation/brave-policies/managed/60-resource-policy.json`: política gerenciada do Brave Flatpak com `HardwareAccelerationModeEnabled=true`, `HighEfficiencyModeEnabled=false` e `BackgroundModeEnabled=false`.
- `overlays/desktop/etc/brave/policies/managed/60-resource-policy.json`: symlink relativo para a política em `/usr/share` (caminho lido pelo wrapper Flatpak).
- `overlays/desktop/usr/share/workstation/flatpak-overrides/com.brave.Browser`: concede `host-os:ro` ao Flatpak do Brave para ler as flags em `/run/host/usr/share/workstation/browsers/chromium-flags.conf`.
- `overlays/desktop/usr/share/workstation/flatpak-overrides/com.google.Chrome`: concede `host-os:ro` ao Flatpak do Chrome para ler as flags em `/run/host/usr/share/workstation/browsers/chromium-flags.conf`.
- `overlays/desktop/usr/share/user-tmpfiles.d/60-browser.conf`: cria diretórios e substitui `brave-flags.conf`/`chrome-flags.conf` e os overrides Flatpak por symlinks (`L+`) para a imagem.
- `overlays/desktop/usr/share/wireplumber/wireplumber.conf.d/60-bluetooth-hfp.conf`: mantém os codecs A2DP (incluindo aptX), remove os HFP de banda larga (`msbc`, `lc3_swb`, `lc3_a127`) e força o microfone Bluetooth em CVSD pelo bug de eSCO duplicado (bluez/bluez#2562).
- `overlays/desktop/usr/share/kde-settings/kde-profile/default/xdg/konsolerc`: define `Workstation.profile` como padrão e oculta a barra de menus via `[MainWindow] MenuBar=Disabled`.
- `overlays/desktop/usr/share/konsole/Workstation.profile`: JetBrainsMono Nerd Font 10.5, espaçamento de linha, margem 12px, cursor sublinhado fixo, scrollbar oculta, `AutoCopySelectedText`, underline de links e `UseFontLineChararacters`.
- `overlays/desktop/usr/share/konsole/TokyoNight.colorscheme`: define paleta escura Tokyo Night com vidro fosco (`Opacity=0.92`, `Blur=true`).
- `overlays/shell/usr/share/starship/starship.toml`: configura prompt Starship em duas linhas estilo minimalista com `right_format`, status de erro, duração e linguagens sob demanda; `50-shell-prompt.sh` prioriza o arquivo de `/usr/share/` sobre configuração local.
- `overlays/shell/usr/share/fastfetch/config.jsonc`: define layout compacto com logo pequeno, ícones Nerd Font e telemetria de hardware (CPU, Dual-GPU, ZRAM, Btrfs), carregado sempre por `50-shell-prompt.sh` com precedência sobre configuração local.
- `overlays/shell/usr/share/workstation/profile.d/50-shell-prompt.sh`: inicializa Starship e exibe Fastfetch uma vez por terminal/aba interativa, fora de IDEs; symlink build-time em `overlays/shell/etc/profile.d/50-shell-prompt.sh`.
- `overlays/shell/usr/share/workstation/profile.d/60-shell-aliases.sh`: aliases de terminal, proteção interativa, wrapper `_ws_topgrade` e atalhos GPU; symlink build-time em `overlays/shell/etc/profile.d/60-shell-aliases.sh`.
- `overlays/shell/usr/share/topgrade/topgrade.toml`: Topgrade não interativo com `bootc = true`; comando `Gear Lever` customizado com `--force` (AppImage em execução) filtra o aviso inofensivo de credenciais do `xdg-dbus-proxy`.

## IA, CDI, Periféricos, Virtualização e Nuvem

- `overlays/rocm/usr/share/workstation/cdi/amdgpu.yaml`: expõe `/dev/kfd` e monta `/dev/dri/amdgpu-render`/`amdgpu-card` em `renderD128`/`card0` com `HSA_OVERRIDE_GFX_VERSION=10.3.0` via CDI `amd.com/gpu` (Podman rootless).
- `overlays/rocm/usr/lib/tmpfiles.d/60-rocm-cdi.conf`: vincula `amdgpu.yaml` em `/run/cdi/` efêmero (padrão escaneado pelo Podman, sem arquivos em `/etc/cdi/`).
- `overlays/rocm/usr/lib/environment.d/60-rocm.conf`: exporta `HSA_OVERRIDE_GFX_VERSION=10.3.0` para compatibilidade AMD ROCm/HIP na RX 6600 XT (`gfx1032` → `gfx1030`) e ativa `RUSTICL_ENABLE=radeonsi` para OpenCL no host.
- `overlays/desktop/usr/lib/environment.d/60-desktop.conf`: exporta `LIBVA_DRIVER_NAME=radeonsi` para aceleração de vídeo AMD determinística; não define `FLATPAK_GL_DRIVERS` global, evitando conflito entre a poda no ambiente do usuário e a reinstalação pelo serviço de sistema.
- `overlays/hardware-x570/etc/sensors.d/60-x570.conf`: oculta canais falsos do IT8792E e aplica labels/computes por endereço ISA (`*-isa-0a40`/`*-isa-0a60`, compatível com nome mainline e com sufixo SIV do driver out-of-tree).
- `overlays/hardware-x570/usr/lib/modules-load.d/60-it87.conf`: carrega o driver `it87` no boot para expor o IT8792E (e o IT8688E nas imagens PoC).
- `overlays/base/usr/lib/udev/rules.d/70-hardware.rules`: aplica `uaccess` em USB/Android ADB-Fastboot (`dc0201`/`ff4201`/`ff4203`, OPPO `22d9`), mantém `renderD*` 0666 do upstream e cria symlinks `dri/amdgpu-render`/`amdgpu-card` por driver.
- `overlays/virt/usr/share/user-tmpfiles.d/60-virt-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) em imagens de VMs de usuário (`libvirt` e `gnome-boxes`).
- `overlays/virt/usr/share/polkit-1/rules.d/60-libvirt.rules`: permite ao grupo `wheel` gerenciar libvirt/KVM localmente sem prompt de senha.
- `overlays/rclone/usr/lib/systemd/user/rclone@.service`: monta remotos Rclone em `/run/user/%U/cloud/%i` com cache VFS e `EnvironmentFile` de `/usr/share/rclone/env/%i.env` sem override local (`ConditionUser=!@system`).
- `overlays/rclone/usr/share/rclone/env/GoogleDrive.env`: configura rate limits (12 TPS), chunks de 64M, lixeira e ocultação de Google Docs.
- `overlays/rclone/usr/share/rclone/env/OneDrive.env`: configura rate limits (5 TPS), Delta API e chunks de 50M para Microsoft Graph.
- `overlays/rclone/usr/share/user-tmpfiles.d/60-rclone-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache VFS do Rclone (`~/.cache/rclone`).

## CI/CD e Assinatura

- `.github/workflows/build.yml`: compila `amd`/`nvidia`/`all` via BlueBuild (`cli_version v0.9.44`, `chunkah` v0.7.1, `max_layers: 128`, `use_cache`, `zstd`), assina com Cosign, verifica a imagem e atesta proveniência; sem SBOM (build com cache ~12-14 min).
- `.github/workflows/build.yml`: em `push` na `main` escolhe sabores afetados por `overlays/`, `files/`, `recipes/` e `cosign.pub`; `workflow_dispatch` e `check-updates` seguem como entradas.
- `.github/workflows/build.yml`: prepara o secret `IT87_MOK_KEY` em `.kinoite-bluebuild/secrets/it87-mok.key` antes do build e remove logo após o step de build (`if: always()`; assinatura estável do driver it87).
- `.github/workflows/check-updates.yml`: descobre receitas a cada 2h (`23 */2 * * *`) e dispara build se o digest da base ou o fingerprint do akmods NVIDIA mudar; guarda de run duplicado inclui `amd`/`nvidia`/`all`/`push`, retentativa e gate de kernel.
- `.github/workflows/cleanup.yml`: mantém 15 versões de imagem (`latest`/cache isentos), poda cache 64-hex além de 128 e limpa runs diariamente (`17 4 * * *`, 7 dias/mínimo 5); roda em push do workflow.
- `.github/dependabot.yml`: verifica semanalmente atualizações das GitHub Actions.
- `.github/workflows/validate.yml`: CI de validação em PR/push com `actionlint`, `zizmor`, `shellcheck`, parsing de configs, pinos CLI, cobertura de `PROJECTS.md`, validade da MOK, `bluebuild validate` e `systemd-analyze`.
- `.github/workflows/check-pins.yml`: checagem semanal dos pinos upstream (`frankcrawford/it87`, BlueBuild CLI, Chunkah) com issue única quando defasados.
- `.github/workflows/notify-failures.yml`: `workflow_run` abre/comenta issue única em falha e fecha automaticamente quando o workflow volta a passar (`main`).
- `.github/workflows/scorecard.yml`: OpenSSF Scorecard semanal com SARIF no code scanning.
- `.github/workflows/security-scan.yml`: varredura Trivy semanal (v0.77.0 fixado por SHA-256) de `kinoite-amd`/`kinoite-nvidia` HIGH/CRITICAL, resumo e issue.
- `.github/renovate.json`: Renovate regex para `cli_version`, `blue-build-tag` e `chunkah-version`.
- `overlays/base/usr/bin/status-alert`: registra alerta crítico no journal e via `wall` quando uma unidade falha.
- `overlays/base/usr/lib/systemd/system/status-alert@.service`: unidade template acionada por `OnFailure`.
- `overlays/base/usr/lib/systemd/system/fwupd-refresh.service.d/60-alert.conf`: `OnFailure=status-alert@%p.service` para o refresh do fwupd.
- `cosign.pub`: chave pública embutida para verificação criptográfica das imagens via Bootc.

## Invariantes e Critérios de Software

- Na `kinoite-nvidia`, a AMD (`amdgpu`) é a GPU primária de display e a NVIDIA fica para CUDA/offload; é proibido bloquear `amdgpu` ou a pilha `nvidia-drm` (`nvidia-drm.modeset=1` permanece na baseline do akmods).
- É proibido fixar tag ou digest (`@sha256:`) em `base-image` nas receitas: a versão vem de `image-version` e o digest é fixado pelo BlueBuild no build.
- É proibido desativar `sulogin` em modos de resgate ou emergência.
- É proibido adicionar kargs obsoletos ou redundantes (`preempt=full`, `nowatchdog`, `tsc=reliable`, `amd_iommu=on`, `iommu=pt`, `amd_pstate=active`).
- É proibido codificar endereços PCI estáticos (`pci-0000:..`) em regras `udev`, specs CDI ou scripts quando houver detecção por driver.
- É proibido escrever em `/usr/etc/` no build (gerado pelo `bootc`/`ostree`) ou mutar `/etc/` em runtime via `tmpfiles.d` `L+`; use `/usr/lib/`, `/usr/share/`, `/run/` ou `overlays/<domain>/etc/` para exceções de build.
- Exceções mantidas em `overlays/*/etc/`: `sudoers.d` (`sudo`), `sensors.d` (`libsensors`), `pki/akmods/certs` (MOK do `akmods`), e symlinks relativos em `fonts/conf.d` (`fontconfig`) e `profile.d` (`profile`/`bashrc`).
- Defaults KDE vão em `/usr/share/kde-settings/kde-profile/default/xdg/` e ICD EGL em `/usr/share/glvnd/egl_vendor.d/`.
- É proibido fazer downgrade de pacotes base ou usar `type: script` nas receitas quando houver solução declarativa.
- Aplicativos GUI devem ser instalados exclusivamente via Flatpak em `recipes/modules/common-flatpaks.yml` (exceção: `gnome-boxes` RPM para integração direta com libvirt/virgl/SPICE).
- Linguagens, SDKs e CLIs de desenvolvimento devem rodar isolados em contêineres Distrobox ou Podman.
- Configurações da imagem têm precedência sobre o host: usar forma declarativa (overlays, `environment.d`, `tmpfiles.d`, `user-tmpfiles.d`, units) e sobrescrever config local divergente (`f+`/`L+`; `C`/`C+` não substituem arquivo existente).
- Preferir configuração declarativa a scripts; usar script somente quando o subsistema não oferecer mecanismo declarativo equivalente e registrar o motivo.
- É proibido tmpfiles/user-tmpfiles de flavor criar ou alterar arquivo em `/etc` ou `$HOME` sem fonte na imagem ou limpeza espelhada no flavor que não o usa; exceções: crypttab, MOK/EFI, `/var`, `/run` e dados/caches do usuário.
