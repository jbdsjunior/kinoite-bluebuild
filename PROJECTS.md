# Diretrizes Lineares do Projeto (kinoite-bluebuild)

## Arquitetura Geral e Hardware

- O projeto é modular, declarativo e organizado em camadas BlueBuild sobre Fedora Kinoite gerenciado via Bootc.
- A árvore `/usr/lib/` e `/usr/share/` concentra as configurações do sistema para manter `/etc/` limpo.
- O flavor `kinoite-amd` atende sistemas 100% AMD sem nenhum arquivo, driver ou karg NVIDIA.
- O flavor `kinoite-cuda` herda toda a base AMD e adiciona a camada de drivers e isolamento headless NVIDIA para CUDA/compute.
- O flavor `kinoite-nvidia` é o teste A/B de display: mesma base comum, NVIDIA primária de display (modeset liberado) e AMD secundária, sem nenhum isolamento headless.
- A estação de referência usa Ryzen 9 5950X, placa Gigabyte X570 AORUS PRO WIFI em UEFI com Secure Boot e fTPM 2.0, 64 GB DDR4 e 32 GB ZRAM zstd.
- A GPU primária é a AMD Radeon RX 6600 XT (`amdgpu`), dedicada a display Wayland, KDE Plasma, Vulkan/VA-API e VMs.
- A GPU secundária é a NVIDIA RTX 3080 Ti (`nvidia`), isolada em modo headless exclusivamente para CUDA, PyTorch e LLMs locais.
- O armazenamento usa NVMe PCIe Gen4 de 1 TB em Btrfs e discos auxiliares de 1 TB; a rede usa Intel I211 GbE e Intel Wi-Fi 6E AX210.
- Os periféricos USB homologados são receptores VXE/Compx (`3554`), headset MCHOSE X9 (`3837`), teclado BY Tech (`258a`), LED ITE (`048d`), mouse Xenta/Beken (`1d57`) e dispositivos Android ADB/Fastboot (`18d1`, `2a70`, `22d9`, `04e8`, `22b8`, `2717`, `05c6`, `0e8d`).

## Estrutura do Repositório e Documentação

- `recipes/` reúne os manifestos (`recipe-*.yml`) e `recipes/modules/` os módulos; exclusivos por flavor: `amd-cleanup.yml` (só `kinoite-amd`), `cuda-nvidia.yml` (só `kinoite-cuda`) e `nvidia-display.yml` (só `kinoite-nvidia`).
- `files/base/` contém as configurações fundamentais do sistema (kernel, ZRAM, rede, segurança, udev, manutenção e utilitários).
- `files/desktop/` contém as configurações de ambiente desktop KDE Plasma (defaults vendor `/usr/share/kde-settings` e conffiles `/etc`), fontes, Konsole e timers Flatpak.
- `files/shell/` contém as configurações de shell, prompt Starship, Fastfetch e wrapper Topgrade.
- `files/rclone/` contém as definições de montagem automática em nuvem via Rclone.
- `files/virt/` contém as configurações de autorização e Btrfs NoCOW de usuário da pilha de virtualização KVM/Libvirt.
- `files/rocm/` contém as configurações da pilha de computação AMD ROCm/HIP (CDI e variáveis de ambiente).
- `files/tailscale/` contém a configuração da zona confiável do firewall para a rede mesh Tailscale.
- `files/nvidia/` contém exclusivamente os arquivos de isolamento headless da GPU NVIDIA do flavor `kinoite-cuda`.
- `files/nvidia-common/` contém o suporte NVIDIA compartilhado pelos flavors `kinoite-cuda` e `kinoite-nvidia` (certificado MOK, power limit, cache CUDA).
- `files/nvidia-display/` contém o delta de display do flavor `kinoite-nvidia` (kargs com modeset e dracut com a pilha DRM NVIDIA); a ausência de blacklist/Pin Mesa é o ponto do teste.
- `files/amd-cleanup/` contém a limpeza espelhada aplicada só à `kinoite-amd` (resíduo de `$HOME` deixado pelos flavors NVIDIA).
- `files/dnf/` contém as definições de repositórios externos RPM em staging do BlueBuild (consumidas por basename pelo módulo `dnf`; nunca pousam na imagem como overlay).
- `PROJECTS.md` mantém o catálogo linear completo de arquitetura, hardware, arquivos e invariantes do projeto.
- `README.md` apresenta visão geral, comandos de troca de imagem e estrutura do repositório em inglês.
- `SECURITY.md` documenta a política de verificação Cosign e permissões mínimas do CI/CD em inglês.
- `docs/POST_INSTALL.md` documenta o guia pós-instalação de TPM 2.0, Rclone e recuperação em português do Brasil.
- `LICENSE` declara a licença Apache 2.0 do projeto.
- `.gitignore` exclui artefatos locais e temporários mantendo regras, documentação e chaves públicas rastreados.
- `.aiignore` reproduz os ignores locais/de agente do `.gitignore` para indexadores de IA (acrescentando `LICENSE`, `*.der`, `.git/`, `.bluebuild-scripts_*/` e contexto frio); o symlink `.ignore` aponta para `.aiignore` (ripgrep).
- `.gitattributes` padroniza finais de linha LF para arquivos de texto e preserva binários `.der`.

## Receitas BlueBuild

- As receitas usam `base-image: ghcr.io/ublue-os/kinoite-main` (Universal Blue) e `image-version: latest`; installer in-image fixado em `v0.9.43` (`blue-build-tag` = `cli_version`) porque `verify_install` usa a chave daquele `cli_version`.
- O digest da base é resolvido pelo BlueBuild no build (`org.opencontainers.image.base.digest`); nunca adicione `@sha256:` ou tag em `base-image`.
- `recipes/recipe-amd.yml`: compila a imagem limpa `kinoite-amd` para sistemas exclusivos AMD e aplica a limpeza de resíduo dos flavors NVIDIA.
- `recipes/recipe-cuda.yml`: compila a imagem `kinoite-cuda` para estações AMD + NVIDIA headless (CUDA/compute).
- `recipes/recipe-nvidia.yml`: compila a imagem `kinoite-nvidia` de teste A/B com NVIDIA como GPU primária de display e AMD secundária.
- `recipes/modules/common-files.yml`: aplica os overlays de domínio compartilhados (`base`, `desktop`, `shell`, `rclone`, `virt`, `rocm`, `tailscale`).
- `recipes/modules/amd-cleanup.yml`: aplica `files/amd-cleanup/` (user-tmpfiles que remove `~/.nv` residual) somente na `kinoite-amd`.
- `recipes/modules/common-final.yml`: aplica em build-time `chmod 0440` em `/etc/sudoers.d/60-bootc-nopasswd` (sem mutação de metadata em runtime) e executa `bootc container lint` como estágio final do build.
- `recipes/modules/common-fonts.yml`: instala Nerd Fonts (`FiraCode`, `JetBrainsMono`, `NerdFontsSymbolsOnly`) e tipografia do sistema RPM (`rsms-inter-vf-fonts`).
- `recipes/modules/common-debloat.yml`: remove bloatware RPM da base (`firefox`, `plasma-discover-rpm-ostree`, `plasma-discover-notifier`, `kaccounts-fedora`, `kdebugsettings`) via `dnf` (`auto-remove: true`), mantendo `plasma-discover` apenas para Flatpak.
- `recipes/modules/common-multimedia.yml`: habilita `rpmfusion` (`cleanup: true`) e instala `ffmpeg`, `pipewire-codec-aptx` (aptX/aptX-HD), `libheif-freeworld`, plugins GStreamer e aceleração AMD (`mesa-va-drivers-freeworld`, `mesa-libOpenCL`).
- `recipes/modules/common-virt.yml`: instala a pilha KVM/libvirt (`@virtualization`, `gnome-boxes`, excluindo `virt-viewer`).
- `recipes/modules/common-tools.yml`: habilita `tailscale.repo` e `terra.repo` (`cleanup: true`), instala `langpacks-pt_BR`, CLI (`topgrade`, `starship`, `fastfetch`, `lm_sensors` p/ `sensors` manual, `tailscale`, `rclone`, `distrobox`, `git-credential-libsecret`) e FUSE2.
- `recipes/modules/cuda-nvidia.yml`: compila `nvidia-open` (`MULTILIB=0`), aplica `files/nvidia-common/` + `files/nvidia/` headless (sobrescrevendo kargs), habilita persistenced/power-limit/CDI e mascara `nvidia-powerd`.
- `recipes/modules/nvidia-display.yml`: compila `nvidia-open` (`MULTILIB=0`), aplica `files/nvidia-common/` e `files/nvidia-display/`, habilita persistenced, o teto de `200 W` e CDI, e não mascara `nvidia-powerd`.
- `recipes/modules/common-flatpaks.yml`: declara os Flatpaks de sistema via `default-flatpaks` v2 (`Gearlever`, `Brave`, `DistroShelf`, `sshpilot`, `MissionCenter`, `Stremio`, `Calculator`, `Decibels`, `Showtime`, `Gwenview`, `Okular`, `qBittorrent`).
- `recipes/modules/common-systemd.yml`: habilita timers de update/bootc e `tailscaled`/`tuned`/`kinoite-grub-menu`; mascara `flatpak-add-fedora-repos`, `rpm-ostreed-automatic.timer`, `NetworkManager-wait-online`, `grub-boot-success.timer`.

## Kernel Arguments e Isolamento NVIDIA

- `initcall_blacklist=simpledrm_platform_driver_init` aplica-se só à `kinoite-cuda` via `00-bluebuild-nvidia-kargs.toml`, evitando conflito de framebuffer em dual-GPU.
- `rd.driver.blacklist=nouveau` e `modprobe.blacklist=nouveau` bloqueiam `nouveau` no initramfs e userspace da imagem `kinoite-cuda`.
- `rd.driver.blacklist=nvidia-drm` e `modprobe.blacklist=nvidia-drm` impedem nó gráfico DRM na NVIDIA preservando nós CUDA (`/dev/nvidia*`).
- `nvidia-drm.modeset=1` aplica-se só à `kinoite-nvidia`, via `10-bluebuild-nvidia-kargs.toml` que reafirma a baseline do akmods sem blacklist de `nvidia-drm`.
- `files/nvidia/usr/lib/bootc/kargs.d/00-bluebuild-nvidia-kargs.toml`: kargs do akmods sem `nvidia-drm.modeset=1`: `initcall_blacklist=simpledrm_platform_driver_init`, blacklist `nouveau`/`nvidia-drm`, `pcie_port_pm=off`.
- `files/base/usr/lib/bootc/kargs.d/10-kinoite-quiet-boot.toml`: kargs de boot gráfico silencioso `rd.systemd.show_status=error` e `systemd.show_status=error`, ocultando linhas de status do systemd entre Plymouth e login sem esconder falhas do journal.
- `files/nvidia/usr/lib/dracut/dracut.conf.d/99-nvidia.conf`: mantém apenas `amdgpu` em `force_drivers` e omite `nvidia_drm`/`nvidia-drm` do initramfs para carregar módulos NVIDIA sob demanda no userspace.
- `files/nvidia/usr/lib/modprobe.d/zz-nvidia-headless.conf`: sobrescreve `nvidia.conf` por precedência alfabética (`zz-`) e bloqueia `nvidia-drm`/`nvidia_drm` redirecionando para `/usr/bin/true`.
- `files/nvidia/usr/lib/environment.d/65-nvidia-headless.conf`: fixa Mesa para EGL/GLX e desabilita o ICD Vulkan NVIDIA (`VK_LOADER_DRIVERS_DISABLE=*nvidia*`) só no flavor headless.
- `files/nvidia-common/usr/lib/environment.d/65-nvidia-cuda.conf`: ordena CUDA por `PCI_BUS_ID` e define `CUDA_CACHE_MAXSIZE=2147483648` nos dois flavors NVIDIA.
- `files/nvidia/usr/share/glvnd/egl_vendor.d/00_mesa.json`: prioriza Mesa EGL para daemons com ambiente limpo (`virtqemud`/`qemu`) pelo scan default de `/usr/share/glvnd/egl_vendor.d` (`00_` antes de `10_nvidia.json`), preservando `10_nvidia.json` para CDI e sem tocar em `/etc`.
- `files/nvidia-common/usr/share/user-tmpfiles.d/60-nvidia-cuda-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache JIT CUDA de usuário (`~/.nv/ComputeCache`).
- `files/amd-cleanup/usr/share/user-tmpfiles.d/60-nvidia-residue.conf`: remove `~/.nv/ComputeCache` (e `~/.nv` se vazio) no login da `kinoite-amd`, limpando resíduo dos flavors NVIDIA após troca de imagem.
- `files/nvidia-common/usr/lib/systemd/system/nvidia-power-limit.service`: aplica `200 W` via `nvidia-smi -pl 200` no boot (`ConditionPathExists=/dev/nvidiactl`), sem `NoNewPrivileges` (evita negação SELinux `nnp_transition`).
- `files/nvidia-common/usr/lib/systemd/system/nvidia-power-limit-resume.service`: reaplica `200 W` após suspensão/hibernação (`ExecStop`+`RemainAfterExit`+`StopWhenUnneeded` via `sleep.target`), sem `NoNewPrivileges` e com falha visível.
- `files/nvidia/etc/xdg/autostart/nvidia-settings-load.desktop`: oculta o autostart do `nvidia-settings` na GPU headless, evitando unidade de usuário falha por ausência de display X.
- `files/nvidia-common/etc/pki/akmods/certs/akmods-ublue.der`: fornece o certificado público MOK para validação dos módulos akmods no Secure Boot.
- `files/nvidia-display/usr/lib/bootc/kargs.d/10-bluebuild-nvidia-kargs.toml`: kargs de display da `kinoite-nvidia`, blacklist `nouveau` e `nvidia-drm.modeset=1`, sem blacklist de `nvidia-drm`.
- `files/nvidia-display/usr/lib/dracut/dracut.conf.d/99-nvidia-display.conf`: força `nvidia`/`nvidia_drm`/`nvidia_modeset`/`nvidia_uvm` no initramfs para modeset precoce da GPU primária.
- `files/nvidia-display/usr/lib/tmpfiles.d/60-nvidia-display.conf`: remove do `/etc` persistente o pin EGL Mesa-first legado deixado pelo flavor headless antigo (limpeza transitória no flavor display).

## Armazenamento, ZRAM, Memória e Segurança

- `files/base/usr/lib/tmpfiles.d/60-btrfs-reclaim.conf`: ativa reclaim dinâmico e periódico de chunks Btrfs (`dynamic_reclaim=1`, `periodic_reclaim=1`) evitando `ENOSPC` falso.
- `files/base/usr/lib/systemd/zram-generator.conf.d/60-zram.conf`: configura swap ZRAM zstd em 50% da RAM até 32 GB.
- `files/base/usr/lib/sysctl.d/90-memory.conf`: ajusta `vm.page-cluster=0` e `vm.swappiness=180` para o swap exclusivo em ZRAM (faixa válida 0–200; doc do kernel recomenda >100 para swap em memória) e `fs.inotify.max_user_instances=8192`.
- `files/base/usr/lib/tmpfiles.d/60-sysctl-runtime.conf`: vincula sysctls em `/run/sysctl.d/` para prevalecer sobre `TuneD` (`reapply_sysctl=1`) sem poluir `/etc/sysctl.d/`.
- `files/base/usr/lib/sysctl.d/90-network.conf`: aplica bloqueio de redirects ICMP.
- `files/base/usr/lib/systemd/resolved.conf.d/60-dns.conf`: aplica DoT oportunista (Control D `p2`, fallback Cloudflare), `DNSSEC=no` e `MulticastDNS=no` (`avahi-daemon`); `Override local DNS` no tailnet faz `tailscale0` sombrear o servidor global.
- `files/tailscale/usr/lib/firewalld/zones/tailscale.xml`: declara zona confiável do firewall para a interface `tailscale0`.
- `files/dnf/tailscale.repo`: configura o repositório oficial da Tailscale com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (mesma justificativa do Terra: evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `files/dnf/terra.repo`: configura o repositório Terra da Fyra Labs com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `files/base/usr/lib/bootc/install/20-kinoite.toml`: define `[install.filesystem.root] type = "btrfs"` e `enforce-container-sigpolicy = true` para instalações Bootc.
- `files/base/etc/sudoers.d/60-bootc-nopasswd`: libera ao grupo `%wheel` com `NOPASSWD` exclusivamente `/usr/bin/bootc upgrade`, `/usr/bin/bootc upgrade --quiet` e `/usr/bin/bootc status`.
- A permissão `0440 root:root` exigida pelo `sudo` em `/etc/sudoers.d/60-bootc-nopasswd` é aplicada em build-time por `recipes/modules/common-final.yml`, sem `tmpfiles` `z` em runtime (bootc trata mudança de metadata em `/etc` como edição local).

## Serviços, Timers e Manutenção

- Timers de atualização rodam com prioridade ociosa (`Nice=19`, `CPUSchedulingPolicy=idle`, `IOSchedulingClass=idle`), jitter e `nm-online`; units de usuário usam `ConditionUser=!@system`.
- `files/base/usr/lib/systemd/system/bootc-fetch-apply-updates.service.d/override.conf`: executa `bootc upgrade --quiet` em prioridade ociosa.
- `files/base/usr/lib/systemd/system/bootc-fetch-apply-updates.timer.d/override.conf`: agenda busca de updates do SO após 1m do boot e a cada 1h, com delay aleatório de 1m.
- `files/base/usr/lib/systemd/system/bootc-fstab-daemon-reload.service`: recarrega o systemd (`daemon-reload`) se `/etc/fstab` estiver mais novo que `/run/systemd/generator`.
- `files/base/usr/lib/systemd/system/bootc-update-crypto-policies.service`: regenera `crypto-policies` quando `/etc` precisa de atualização (`ConditionNeedsUpdate=/etc`), ordenado antes de `systemd-confext.service`; `ca-trust` fica com o `atomic-update-ca-trust` upstream.
- `files/base/usr/lib/systemd/system/flatpak-nuke-fedora.service`: remove remotes Flatpak residuais `fedora`/`fedora-testing` (inclusive desabilitados, com `--force`) a cada boot, mantendo apenas Flathub e propagando falhas.
- `files/base/usr/lib/systemd/system/systemd-remount-fs.service.d/60-composefs.conf`: aplica `ConditionPathIsReadWrite=/` para pular a remontagem em root composefs `ro` (Bugzilla 2348934).
- `files/desktop/usr/lib/systemd/system/flatpak-system-update.service`: atualiza Flatpaks de sistema e remove runtimes órfãos apenas com rede online.
- `files/desktop/usr/lib/systemd/system/flatpak-system-update.timer`: dispara atualização de Flatpaks de sistema após 10m do boot e a cada 6h (sem `Persistent=true`, para o atraso pós-boot valer também após períodos desligado).
- `files/desktop/usr/lib/systemd/user/flatpak-user-update.service`: atualiza Flatpaks de usuário e limpa runtimes sem uso apenas com rede online (`ConditionUser=!@system`).
- `files/desktop/usr/lib/systemd/user/flatpak-user-update.timer`: dispara atualização de Flatpaks de usuário após 12m do login e a cada 6h (`ConditionUser=!@system`, sem `Persistent=true` para o atraso pós-login valer também após logout).
- `files/base/usr/lib/systemd/user/podman.socket.d/60-greeter-guard.conf` e `files/base/usr/lib/systemd/user/podman.service.d/60-greeter-guard.conf`: aplicam `ConditionUser=!@system` para ignorar o greeter `plasmalogin`.
- `files/base/usr/lib/systemd/user/podman-restart.service.d/60-greeter-guard.conf`, `files/base/usr/lib/systemd/user/podman-auto-update.service.d/60-greeter-guard.conf`: `ConditionUser=!@system`.
- `files/base/usr/lib/systemd/user/podman-auto-update.timer.d/60-greeter-guard.conf`: aplica `ConditionUser=!@system` ao timer de auto-update do Podman.
- `files/base/usr/bin/kinoite-setup-tpm`: vincula partição LUKS2 ao fTPM 2.0 (PCRs 7+14) com suporte a PIN, chave de recuperação e atualização segura de `/etc/crypttab`.
- `files/base/usr/bin/kinoite-grub-menu`: instala/atualiza `/boot/grub2/custom.cfg` de forma idempotente, remontando `/boot` rw apenas no namespace privado da unidade.
- `files/base/usr/share/kinoite/grub-custom.cfg`: drop-in lido pelo `41_custom.cfg` do bootupd que oculta o menu do GRUB com espera invisível de 1s (`Esc`/`F4`/`F8` abre o menu), respeitando `menu_auto_hide=0` e `menu_show_once_timeout`.
- `files/base/usr/lib/bootupd/grub2-static/configs.d/12-kinoite-menu-hidden.cfg`: aplica o menu oculto de 1s em instalações novas/regeneração do `grub.cfg` estático antes do `14_menu_show_once.cfg`.
- `files/base/usr/lib/systemd/system/kinoite-grub-menu.service`: oneshot `PrivateMounts=yes` habilitada em `common-systemd.yml` para instalar o `custom.cfg` em instalações existentes a cada boot, sem mascarar falhas do script.

## Desktop KDE, Navegadores e Terminal

- `files/desktop/etc/fonts/conf.d/64-font-aliases.conf`: define aliases de fontes (`Inter Variable`, `JetBrainsMono Nerd Font`, `FiraCode Nerd Font`) preservando preferências de renderização do usuário no KDE.
- `files/desktop/usr/share/kde-settings/kde-profile/default/xdg/kwinrc`: ativa o script KWin `kinoite-window-center` (`[Plugins]`) para novas janelas no Wayland; o posicionamento centralizado nativo (`Placement=Centered`) é o default compilado do KWin e não é repetido aqui.
- `files/desktop/usr/share/kwin/scripts/kinoite-window-center/metadata.json`: registra o manifesto KWin/Script `kinoite-window-center` para o Plasma 6.
- `files/desktop/usr/share/kwin/scripts/kinoite-window-center/contents/code/main.js`: centraliza janelas normais novas na área útil do monitor (`KWin.PlacementArea`) sem reescrever geometria já centralizada, contornando falhas de posicionamento em Wayland.
- `files/desktop/usr/share/kde-settings/kde-profile/default/xdg/kded5rc`: desativa o módulo KDED `browserintegrationflatpakintegrator` (`autoload=false`) lido pelo `kded6`, impedindo criação de `~/.var/app/` de navegadores Flatpak não instalados.
- `files/desktop/usr/share/kinoite/browsers/brave-flags.conf`: flags declarativas do Brave Flatpak (Wayland nativo, rasterização GPU/zero-copy e decode VA-API `AcceleratedVideoDecodeLinuxGL` na AMD).
- `files/desktop/usr/share/user-tmpfiles.d/60-browser-flags.conf`: cria (`C`, só se ausente) as flags em `~/.var/app/com.brave.Browser/config/brave-flags.conf` sem sobrescrever edição do usuário.
- `files/desktop/usr/share/wireplumber/wireplumber.conf.d/60-bluetooth-hfp.conf`: mantém os codecs A2DP (incluindo aptX), remove os HFP de banda larga (`msbc`, `lc3_swb`, `lc3_a127`) e força o microfone Bluetooth em CVSD pelo bug de eSCO duplicado (bluez/bluez#2562).
- `files/desktop/usr/share/kde-settings/kde-profile/default/xdg/konsolerc`: define `Kinoite.profile` como padrão e oculta a barra de menus via `[MainWindow] MenuBar=Disabled`.
- `files/desktop/usr/share/konsole/Kinoite.profile`: fonte JetBrainsMono Nerd Font 10.5, espaçamento de linha, margem 12px, cursor sublinhado fixo, barra de rolagem oculta e interação (`AutoCopySelectedText`, sublinhado de links/arquivos, `UseFontLineChararacters` do upstream).
- `files/desktop/usr/share/konsole/Kinoite.colorscheme`: define paleta escura Tokyo Night com vidro fosco (`Opacity=0.92`, `Blur=true`).
- `files/shell/usr/share/starship/starship.toml`: configura prompt Starship em duas linhas estilo minimalista com `right_format`, status de erro, duração e linguagens sob demanda.
- `files/shell/usr/share/fastfetch/config.jsonc`: define layout compacto com logo pequeno, ícones Nerd Font e telemetria de hardware (CPU, Dual-GPU, ZRAM, Btrfs), carregado diretamente por `50-shell-prompt.sh` quando o usuário não tiver configuração própria.
- `files/shell/etc/profile.d/50-shell-prompt.sh`: inicializa Starship e exibe Fastfetch uma vez por terminal/aba interativa (sem repetir em subshells), fora de IDEs embutidas.
- `files/shell/etc/profile.d/60-shell-aliases.sh`: define aliases de terminal, proteção interativa (`cp -i`, `mv -i`, `rm -i`), wrapper `_kinoite_topgrade` e atalhos de diagnóstico/manutenção (`gpu-status` e `gpu-watch`).
- `files/shell/usr/share/topgrade/topgrade.toml`: Topgrade não interativo com `bootc = true`; passo `gearlever` nativo desabilitado e substituído por comando customizado com `--force` (AppImage em execução).

## IA, CDI, Periféricos, Virtualização e Nuvem

- `files/rocm/etc/cdi/amdgpu.yaml`: expõe `/dev/kfd`, `/dev/dri/renderD128` e `/dev/dri/card0` com `HSA_OVERRIDE_GFX_VERSION=10.3.0` via CDI `amd.com/gpu`.
- `files/rocm/usr/lib/environment.d/60-rocm.conf`: exporta `HSA_OVERRIDE_GFX_VERSION=10.3.0` para compatibilidade AMD ROCm/HIP na RX 6600 XT (`gfx1032` → `gfx1030`) e ativa `RUSTICL_ENABLE=radeonsi` para OpenCL no host.
- `files/desktop/usr/lib/environment.d/60-desktop.conf`: exporta `LIBVA_DRIVER_NAME=radeonsi`.
- `files/base/usr/lib/udev/rules.d/70-hardware.rules`: aplica `uaccess` aos periféricos USB e interfaces Android ADB/Fastboot (`dc0201`/`ff4201`/`ff4203`, incluindo OPPO `22d9`); render nodes já são cobertos pelo upstream (`renderD*` 0666).
- `files/virt/usr/share/user-tmpfiles.d/60-virt-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) em imagens de VMs de usuário (`libvirt` e `gnome-boxes`).
- `files/virt/usr/share/polkit-1/rules.d/60-libvirt.rules`: permite ao grupo `wheel` gerenciar libvirt/KVM localmente sem prompt de senha.
- `files/rclone/usr/lib/systemd/user/rclone@.service`: monta remotos Rclone em `/run/user/%U/cloud/%i` com cache VFS e `EnvironmentFile` de `/usr/share/rclone/env/%i.env` (`ConditionUser=!@system`).
- `files/rclone/usr/share/rclone/env/GoogleDrive.env`: configura rate limits (12 TPS), chunks de 64M, lixeira e ocultação de Google Docs.
- `files/rclone/usr/share/rclone/env/OneDrive.env`: configura rate limits (5 TPS), Delta API e chunks de 50M para Microsoft Graph.
- `files/rclone/usr/share/user-tmpfiles.d/60-rclone-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache VFS do Rclone (`~/.cache/rclone`).

## CI/CD e Assinatura

- `.github/workflows/build.yml`: compila `amd`, `cuda`, `nvidia` ou `all` via BlueBuild (`chunkah: true`, `max_layers: 256`, `zstd`, `verify_install: true`, `maximize_build_space: true`) e assina com Cosign.
- `.github/workflows/check-updates.yml`: descobre receitas dinamicamente a cada 2 horas (`23 */2 * * *`) e dispara build se o digest difere do último publicado (guarda de run duplicado, retentativa pós-falha e gate `ostree.linux`/akmods para `cuda`/`nvidia`).
- `.github/workflows/cleanup.yml`: remove versões antigas das imagens mantendo as 15 mais recentes (`latest` isenta) e limpa históricos de runs diariamente em horário off-peak (`17 4 * * *`) mantendo 7 dias e mínimo de 5 runs.
- `.github/dependabot.yml`: verifica semanalmente atualizações das GitHub Actions.
- `cosign.pub`: chave pública embutida para verificação criptográfica das imagens via Bootc.

## Invariantes e Critérios de Software

- É proibido adicionar `nvidia-drm.modeset=1` ou permitir render nodes DRM na GPU secundária NVIDIA da `kinoite-cuda`; na `kinoite-nvidia` de teste o inverso vale (modeset obrigatório, sem blacklist de `nvidia-drm`).
- É proibido fixar tag ou digest (`@sha256:`) em `base-image` nas receitas: a versão vem de `image-version` e o digest é fixado pelo BlueBuild no build.
- É proibido desativar `sulogin` em modos de resgate ou emergência.
- É proibido adicionar kargs obsoletos ou redundantes (`preempt=full`, `nowatchdog`, `tsc=reliable`, `amd_iommu=on`, `iommu=pt`, `amd_pstate=active`).
- É proibido codificar endereços PCI estáticos (`pci-0000:..`) em regras `udev`, specs CDI ou scripts quando houver detecção por driver.
- É proibido colocar configurações em `/etc/` quando o subsistema suportar `/usr/lib/` ou `/usr/share/` (exceções: `profile.d`, `fonts/conf.d`, `xdg/autostart`, `cdi`, `pki/akmods/certs`, `sudoers.d`).
- Defaults KDE vão em `/usr/share/kde-settings/kde-profile/default/xdg/` e ICD EGL em `/usr/share/glvnd/egl_vendor.d/`.
- É proibido fazer downgrade de pacotes base ou usar `type: script` nas receitas quando houver solução declarativa.
- Aplicativos GUI devem ser instalados exclusivamente via Flatpak em `recipes/modules/common-flatpaks.yml` (exceção: `gnome-boxes` RPM para integração direta com libvirt/virgl/SPICE).
- Linguagens, SDKs e CLIs de desenvolvimento devem rodar isolados em contêineres Distrobox ou Podman.
- Configurações padrão devem ser herdadas de `/usr/share/` e `/etc/xdg/`; quando um sandbox exigir arquivo em `$HOME`, provisiona-se de forma determinística via `user-tmpfiles.d` (`C`, sem sobrescrever edição do usuário).
- É proibido tmpfiles/user-tmpfiles de flavor criar ou alterar arquivo em `/etc` ou `$HOME` sem fonte na imagem ou limpeza espelhada no flavor que não o usa; exceções: crypttab, MOK/EFI, `/var`, `/run` e dados/caches do usuário.
