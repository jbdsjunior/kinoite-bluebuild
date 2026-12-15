# Diretrizes Lineares do Projeto (kinoite-bluebuild)

## Arquitetura Geral e Hardware

- O projeto é modular, declarativo e organizado em camadas BlueBuild sobre Fedora Kinoite gerenciado via Bootc.
- A árvore `/usr/lib/` e `/usr/share/` concentra as configurações do sistema para manter `/etc/` limpo.
- O flavor `kinoite-amd` atende sistemas 100% AMD sem nenhum arquivo, driver ou karg NVIDIA.
- O flavor `kinoite-cuda` herda toda a base AMD e adiciona a camada de drivers e isolamento headless NVIDIA para CUDA/compute.
- A estação de referência usa Ryzen 9 5950X (escalonamento via `amd-pstate-epp` quando `CPPC`/`CPPC Preferred Cores` estão habilitados na UEFI), placa Gigabyte X570 AORUS PRO WIFI em UEFI com Secure Boot e fTPM 2.0, 64 GB DDR4 e 32 GB ZRAM zstd.
- A GPU primária é a AMD Radeon RX 6600 XT (`amdgpu`), dedicada a display Wayland, KDE Plasma, Vulkan/VA-API e VMs.
- A GPU secundária é a NVIDIA RTX 3080 Ti (`nvidia`), isolada em modo headless exclusivamente para CUDA, PyTorch e LLMs locais.
- O armazenamento usa NVMe PCIe Gen4 de 1 TB em Btrfs e discos auxiliares de 1 TB; a rede usa Intel I211 GbE e Intel Wi-Fi 6E AX210.
- Os periféricos USB homologados são receptores VXE/Compx (`3554`), headset MCHOSE X9 (`3837`), teclado BY Tech (`258a`), LED ITE (`048d`) e dispositivos Android ADB/Fastboot (`18d1`, `2a70`, `22d9`, `04e8`, `22b8`, `2717`, `05c6`, `0e8d`).

## Estrutura do Repositório e Documentação

- `recipes/` reúne os manifestos principais (`recipe-*.yml`) e `recipes/modules/` reúne os módulos compartilhados (`common-*.yml`, exceto `cuda-nvidia.yml`, exclusivo do flavor `kinoite-cuda`).
- `files/base/` contém as configurações fundamentais do sistema (kernel, ZRAM, rede, segurança, udev, manutenção e utilitários).
- Decisão (KIN-07): manter `files/base/` como domínio catch-all por destino (não por função), misturando sysctl, systemd, sudoers, tmpfiles, udev, TPM (`kinoite-setup-tpm`) e helpers de bootc (`kinoite-check-kargs`, `kinoite-update-notify`) sob o mesmo overlay; reavaliar se `files/base/` passar de 40 arquivos (hoje 26) ou se um novo domínio emergir dessas funções.
- `files/desktop/` contém as configurações de ambiente desktop KDE Plasma, fontes, Konsole e timers Flatpak.
- `files/shell/` contém as configurações de shell, prompt Starship, Fastfetch e wrapper Topgrade.
- `files/rclone/` contém as definições de montagem automática em nuvem via Rclone.
- `files/virt/` contém as configurações de autorização e Btrfs NoCOW de usuário da pilha de virtualização KVM/Libvirt.
- `files/rocm/` contém as configurações da pilha de computação AMD ROCm/HIP (CDI e variáveis de ambiente).
- `files/tailscale/` contém a configuração da zona confiável do firewall para a rede mesh Tailscale.
- `files/nvidia/` contém exclusivamente os arquivos de suporte e isolamento da GPU NVIDIA.
- `files/dnf/` contém as definições de repositórios externos RPM em staging do BlueBuild (consumidas por basename pelo módulo `dnf`; nunca pousam na imagem como overlay).
- `scripts/validate.sh` é o ponto de entrada rastreado da validação local: executa o auditor local quando `.agents/` está presente e, em clone limpo, roda a auditoria embutida (seções 1 a 3) com os mesmos módulos de checagem.
- `scripts/lib/audit-checks.sh` concentra as seções 1 a 3 (sintaxe e permissões, integridade de receitas e overlays, cobertura do `PROJECTS.md`), incluindo o guard de `base-image` e o guard de consistência de `HSA_OVERRIDE_GFX_VERSION` entre `environment.d` e a spec CDI, e é carregado tanto pelo `scripts/validate.sh` quanto pelo auditor local.
- `scripts/compare-image-delta.sh` compara duas tags publicadas via `skopeo` (só manifests, sem pull) e reporta camadas totais, compartilhadas e bytes do delta, tornando auditável o custo do rechunk e o efeito do baseline do plano de camadas depois de cada build.
- `PROJECTS.md` mantém o catálogo linear completo de arquitetura, hardware, arquivos e invariantes do projeto.
- `README.md` apresenta visão geral, comandos de troca de imagem e estrutura do repositório em inglês, delegando build e validação ao `docs/BUILDING.md`.
- `docs/BUILDING.md` documenta pipeline de build, validação local, rotina manual de pin bump e checklist de migração Fedora 45 → 46 em inglês.
- `SECURITY.md` documenta a política de verificação Cosign e permissões mínimas do CI/CD em inglês.
- `docs/POST_INSTALL.md` documenta o guia pós-instalação de TPM 2.0, Rclone, manutenção, recuperação e ruído conhecido de log em português do Brasil.
- `LICENSE` declara a licença Apache 2.0 do projeto.
- `.gitignore` exclui artefatos locais e temporários mantendo regras, documentação e chaves públicas rastreados.
- `.aiignore` espelha a seção de agente do `.gitignore` para indexadores de IA (acrescenta `LICENSE`, `*.der`, `.git/` e os arquivos de contexto frio de CI/auditoria/instalação); não substitui o `.gitignore`. O symlink rastreado `.ignore` aponta para `.aiignore`, expondo o mesmo contrato às ferramentas que leem `.ignore` (ripgrep).
- `.gitattributes` padroniza finais de linha LF para arquivos de texto e preserva binários `.der`.

## Receitas BlueBuild

- Ambas as receitas usam `base-image: quay.io/fedora-ostree-desktops/kinoite` (nome de repositório puro, sem tag ou digest) com `image-version: 45`, o mesmo compose OSTree acompanhado pelo Universal Blue akmods, mantendo o kernel da base alinhado aos kmods NVIDIA.
- O digest da imagem base é resolvido pelo próprio BlueBuild a cada `generate`/build e fixado no `ARG BASE_IMAGE="...@sha256:..."` e no label `org.opencontainers.image.base.digest`; adicionar `@sha256:` ou tag em `base-image` gera referência inválida (`repo@sha256:...:45`) e aborta o build, por isso o guard da seção 2 da auditoria local rejeita esse formato.
- `recipes/recipe-amd.yml`: compila a imagem limpa `kinoite-amd` para sistemas exclusivos AMD.
- `recipes/recipe-cuda.yml`: compila a imagem `kinoite-cuda` para estações AMD + NVIDIA headless (CUDA/compute).
- `recipes/modules/common-files.yml`: aplica os overlays de domínio compartilhados (`base`, `desktop`, `shell`, `rclone`, `virt`, `rocm`, `tailscale`).
- `recipes/modules/common-fonts.yml`: instala Nerd Fonts (`FiraCode`, `JetBrainsMono`, `NerdFontsSymbolsOnly`) e tipografia do sistema RPM (`rsms-inter-vf-fonts`).
- `recipes/modules/common-debloat.yml`: remove bloatware RPM da imagem base (`firefox`, `plasma-discover-rpm-ostree`, `plasma-discover-notifier`) via módulo `dnf` com `auto-remove: true`.
- `recipes/modules/common-core.yml`: instala localização essencial (`langpacks-pt_BR`).
- `recipes/modules/common-multimedia.yml`: habilita `rpmfusion` (uma única vez, com `cleanup: true`) e instala a pilha multimídia completa, codecs proprietários (`ffmpeg`, `libheif-freeworld`, GStreamer plugins extras, freeworld e ugly) e a aceleração gráfica/computacional AMD (`mesa-va-drivers-freeworld`, `mesa-libOpenCL`).
- `recipes/modules/common-virt.yml`: instala a pilha KVM/libvirt (`@virtualization`, `libvirt-nss`, `gnome-boxes`, excluindo `virt-viewer`).
- `recipes/modules/common-tools.yml`: habilita `tailscale.repo` e `terra.repo` (com `cleanup: true`) e instala ferramentas CLI, monitoramento, containers, sync, credenciais e rede (`lm_sensors`, `topgrade`, `starship`, `fastfetch`, `tailscale`, `rclone`, `distrobox`, `git-credential-libsecret`) além da pilha FUSE2 de AppImage (`fuse` e `fuse-libs`, ausentes na Kinoite upstream, que só traz `fuse3`; fornecem `libfuse.so.2` e o helper setuid `/usr/bin/fusermount`).
- `recipes/modules/cuda-nvidia.yml`: compila `nvidia-open` via akmods (`MULTILIB=0`), aplica os arquivos de `files/nvidia/` (ordem `akmods` → `files` é estrutural: o TOML de kargs do repositório sobrescreve o gerado, removendo `nvidia-drm.modeset=1`), habilita `nvidia-persistenced.service`, `nvidia-power-limit.service`, `nvidia-power-limit-resume.service`, `nvidia-cdi-refresh.service` e `nvidia-cdi-refresh.path` (geração explícita da spec CDI NVIDIA, sem depender só do preset do akmods) e mascara `nvidia-powerd.service`.
- `recipes/modules/common-flatpaks.yml`: declara os 15 aplicativos Flatpak de sistema ativos via módulo `default-flatpaks` v2 (`Gearlever`, `Brave`, `VS Code`, `DistroShelf`, `sshpilot`, `Kate`, `Calculator`, `kclock`, `okular`, `MissionCenter`, `Stremio`, `Decibels`, `Showtime`, `Gwenview` e `qBittorrent`).
- `recipes/modules/common-systemd.yml`: habilita `bootc-fetch-apply-updates.timer`, `bootc-fstab-daemon-reload.service` e `bootc-update-crypto-policies.service`, `flatpak-nuke-fedora.service`, `flatpak-system-update.timer`, `tailscaled.service` e `tuned.service` (reaplicação de `/run/sysctl.d` pelo TuneD) no sistema, mascara `flatpak-add-fedora-repos.service`, `NetworkManager-wait-online.service`, `dnf-makecache.timer`, `intel_lpmd.service`, `thermald.service`, `mcelog.service`, `mdmonitor.service`, `vboxservice.service` e `vmtoolsd.service`, e habilita `flatpak-user-update.timer`, `podman.socket`, `podman-auto-update.timer` e `podman-restart.service` no usuário, mascara `grub-boot-success.timer` no usuário (deixando `systemd-resolved`, `firewalld`, `fstrim.timer`, `smartd.service`, `systemd-oomd.service` e sockets modulares do `libvirt` aos presets upstream e mantendo `ModemManager.service` desmascarado para evitar erros D-Bus).

## Kernel Arguments e Isolamento NVIDIA

- `initcall_blacklist=simpledrm_platform_driver_init` é aplicado exclusivamente na variante `kinoite-cuda` via `00-bluebuild-nvidia-kargs.toml` para evitar conflito de framebuffer em dual-GPU (deixando `kinoite-amd` usar `simpledrm` nativo com `kmscon` no Fedora 45).
- `rd.driver.blacklist=nouveau` e `modprobe.blacklist=nouveau` bloqueiam `nouveau` no initramfs e userspace da imagem `kinoite-cuda`.
- `rd.driver.blacklist=nvidia-drm` e `modprobe.blacklist=nvidia-drm` impedem nó gráfico DRM na NVIDIA preservando nós CUDA (`/dev/nvidia*`).
- `files/nvidia/usr/lib/bootc/kargs.d/00-bluebuild-nvidia-kargs.toml`: sobrescreve os kargs do akmods eliminando `nvidia-drm.modeset=1`, aplicando `initcall_blacklist=simpledrm_platform_driver_init` e blacklist de `nouveau` e `nvidia-drm`.
- `files/nvidia/usr/lib/dracut/dracut.conf.d/99-nvidia.conf`: mantém apenas `amdgpu` em `force_drivers` e omite `nvidia_drm`/`nvidia-drm` do initramfs para carregar módulos NVIDIA sob demanda no userspace.
- `files/nvidia/usr/lib/modprobe.d/zz-nvidia-headless.conf`: sobrescreve `nvidia.conf` por precedência alfabética (`zz-`) e bloqueia `nvidia-drm`/`nvidia_drm` redirecionando para `/usr/bin/true`.
- `files/nvidia/usr/lib/environment.d/65-nvidia-headless.conf`: força `__EGL_VENDOR_LIBRARY_FILENAMES`, `__GLX_VENDOR_LIBRARY_NAME=mesa` e `VK_LOADER_DRIVERS_DISABLE=*nvidia*`, fixa `CUDA_DEVICE_ORDER=PCI_BUS_ID` e amplia `CUDA_CACHE_MAXSIZE` para 2 GiB mantendo a RTX 3080 Ti reservada para CUDA/CDI.
- `files/nvidia/usr/lib/tmpfiles.d/60-nvidia-headless.conf`: prioriza Mesa EGL via symlink `/etc/glvnd/egl_vendor.d/00_mesa.json` para daemons com ambiente limpo (`virtqemud`/`qemu`) preservando `10_nvidia.json` para CDI.
- `files/nvidia/usr/share/user-tmpfiles.d/60-nvidia-cuda-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache JIT CUDA de usuário (`~/.nv/ComputeCache`).
- `files/nvidia/usr/lib/systemd/system/nvidia-power-limit.service`: aplica limite declarativo de potência de `200 W` via `nvidia-smi -pl 200` no boot (`ConditionPathExists=/dev/nvidiactl`).
- `files/nvidia/usr/lib/systemd/system/nvidia-power-limit-resume.service`: reaplica os `200 W` após o retorno de suspensão/hibernação pelo padrão `sleep.target` do `systemd.special` (`WantedBy=sleep.target`, `RemainAfterExit=yes`, `StopWhenUnneeded=yes`, comando no `ExecStop=`).
- `files/nvidia/etc/pki/akmods/certs/akmods-ublue.der`: fornece o certificado público MOK para validação dos módulos akmods no Secure Boot.

## Armazenamento, ZRAM, Memória e Segurança

- `files/base/usr/lib/tmpfiles.d/60-btrfs-reclaim.conf`: ativa reclaim dinâmico e periódico de chunks Btrfs (`dynamic_reclaim=1`, `periodic_reclaim=1`) evitando `ENOSPC` falso.
- `files/base/usr/bin/kinoite-btrfs-compression` e `files/base/usr/lib/systemd/system/kinoite-btrfs-compression.service`: aplicam a propriedade `compression=zstd:1` nas subvolumes Btrfs sob `/var` no boot, porque o ostree monta o superbloco (`rootflags=subvol=root`) antes do `systemd-fstab-generator` e o `compress=` do `/etc/fstab` é ignorado; a propriedade persiste no subvolume, não depende de opção de montagem e só afeta dados escritos depois (dados existentes exigem desfragmentação manual).
- `files/base/usr/lib/systemd/zram-generator.conf.d/60-zram.conf`: configura swap ZRAM zstd em 50% da RAM até 32 GB.
- `files/base/usr/lib/sysctl.d/90-memory.conf`: ajusta `vm.page-cluster=0` e `vm.swappiness=180` para o swap exclusivo em ZRAM (faixa válida 0–200; doc do kernel recomenda >100 para swap em memória) e `fs.inotify.max_user_instances=8192`.
- `files/base/usr/lib/tmpfiles.d/60-sysctl-runtime.conf`: registra symlinks efêmeros dos sysctls em `/run/sysctl.d/` para prevalecer sobre o TuneD (`reapply_sysctl=1`) sem poluir `/etc/sysctl.d/`; o TuneD é habilitado explicitamente em `common-systemd.yml` para não depender apenas do preset upstream.
- `files/base/usr/lib/sysctl.d/90-network.conf`: aplica bloqueio de redirects ICMP.
- `files/base/usr/lib/systemd/resolved.conf.d/60-dns.conf`: aplica DNS-over-TLS oportunista (`DNSOverTLS=opportunistic`) com Control D (`p2`), fallback Cloudflare, compatibilidade com MagicDNS da Tailscale e `MulticastDNS=no` (delegando mDNS ao `avahi-daemon`).
- `files/tailscale/usr/lib/firewalld/zones/tailscale.xml`: declara zona confiável do firewall para a interface `tailscale0`.
- `files/dnf/tailscale.repo`: configura o repositório oficial da Tailscale com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (mesma justificativa do Terra: evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `files/dnf/terra.repo`: configura o repositório Terra da Fyra Labs com `baseurl` direto, `gpgcheck=1` e `repo_gpgcheck=0` (evitando falhas transitórias de CDN em `repomd.xml.asc`).
- `files/base/usr/lib/bootc/install/20-kinoite.toml`: define `root-fs-type = "btrfs"` e `enforce-container-sigpolicy = true` para instalações Bootc.
- `files/base/etc/sudoers.d/60-bootc-nopasswd`: libera ao grupo `%wheel` com `NOPASSWD` exclusivamente `/usr/bin/bootc upgrade`, `/usr/bin/bootc upgrade --quiet` e `/usr/bin/bootc status`.
- `files/base/usr/lib/tmpfiles.d/60-bootc-sudoers.conf`: garante permissão `0440 root:root` exigida pelo `sudo` em `/etc/sudoers.d/60-bootc-nopasswd`.

## Serviços, Timers e Manutenção

- Os timers de atualização rodam em prioridade ociosa (`Nice=19`, `CPUSchedulingPolicy=idle`, `IOSchedulingClass=idle`) com jitter de `10m`–`15m` e `ExecCondition=/usr/bin/nm-online -q -t 60`; units de usuário incluem `ConditionUser=!@system` para ignorar o greeter `plasmalogin`.
- `files/base/usr/lib/systemd/system/bootc-fetch-apply-updates.service.d/override.conf`: executa `bootc upgrade --quiet` (`Type=oneshot`, `nm-online`) em prioridade ociosa e, via `ExecStartPost`, chama `kinoite-update-notify` com `StateDirectory=kinoite-update-notify` para avisar sessões gráficas ativas quando há deployment staged.
- `files/base/usr/lib/systemd/system/bootc-fetch-apply-updates.timer.d/override.conf`: agenda busca de updates do SO após 15m do boot e a cada 6h (`Persistent=true`).
- `files/base/usr/lib/systemd/system/bootc-fstab-daemon-reload.service`: executa `systemctl daemon-reload` após `bootc-fstab-edit.service` e `local-fs.target` quando `/etc/fstab` estiver mais novo que `/run/systemd/generator`, evitando avisos de `fstab` desatualizado no `mount`.
- `files/base/usr/lib/systemd/system/bootc-update-crypto-policies.service`: regenera os backends de `crypto-policies` apenas quando `/etc` está desatualizado (`ConditionNeedsUpdate=/etc`, antes de `systemd-update-done.service`) após atualizações Bootc; a confiança CA (`ca-trust`) é responsabilidade do `atomic-update-ca-trust.service` upstream da imagem base (não duplicar: os dois sem lock brigam na regeneração).
- `files/base/usr/lib/systemd/system/flatpak-nuke-fedora.service`: remove remotes Flatpak residuais `fedora`/`fedora-testing` na primeira inicialização (`ConditionPathExists=!/var/lib/flatpak/.fedora-initialized`) mantendo apenas Flathub.
- `files/base/usr/lib/systemd/system/systemd-remount-fs.service.d/60-composefs.conf`: aplica `ConditionPathIsReadWrite=/` para pular a remontagem quando o root já está `ro` no composefs, eliminando a falha recorrente do `systemd-remount-fs.service` (workaround upstream Bugzilla 2348934 até a correção do bootc).
- `files/desktop/usr/lib/systemd/system/flatpak-system-update.service`: atualiza Flatpaks de sistema e remove runtimes órfãos apenas com rede online.
- `files/desktop/usr/lib/systemd/system/flatpak-system-update.timer`: dispara atualização de Flatpaks de sistema após 10m do boot e a cada 6h (sem `Persistent=true`, para o atraso pós-boot valer também após períodos desligado).
- `files/desktop/usr/lib/systemd/user/flatpak-user-update.service`: atualiza Flatpaks de usuário e limpa runtimes sem uso apenas com rede online (`ConditionUser=!@system`).
- `files/desktop/usr/lib/systemd/user/flatpak-user-update.timer`: dispara atualização de Flatpaks de usuário após 12m do login e a cada 6h (`ConditionUser=!@system`, sem `Persistent=true` para o atraso pós-login valer também após logout).
- `files/base/usr/lib/systemd/user/podman.socket.d/60-greeter-guard.conf`, `files/base/usr/lib/systemd/user/podman.service.d/60-greeter-guard.conf`, `files/base/usr/lib/systemd/user/podman-restart.service.d/60-greeter-guard.conf`, `files/base/usr/lib/systemd/user/podman-auto-update.service.d/60-greeter-guard.conf` e `files/base/usr/lib/systemd/user/podman-auto-update.timer.d/60-greeter-guard.conf`: aplicam `ConditionUser=!@system` para impedir que o greeter `plasmalogin` (sem faixas `subuid`/`subgid`) execute Podman rootless e gere erros no journal a cada login.
- `files/base/usr/bin/kinoite-setup-tpm`: vincula partição LUKS2 ao fTPM 2.0 (PCRs 7+14) com suporte a PIN, chave de recuperação e atualização segura de `/etc/crypttab`.
- `files/base/usr/bin/kinoite-check-kargs`: compara os kargs de `/usr/lib/bootc/kargs.d/*.toml` com `rpm-ostree kargs`, lista os ausentes e imprime o comando `rpm-ostree kargs --append=...` para aplicá-los; essencial no `kinoite-cuda` após `bootc switch`/rebase para preservar o isolamento headless.
- `files/base/usr/bin/kinoite-update-notify`: lê `bootc status --json`, extrai o digest do deployment staged e envia `notify-send` às sessões gráficas locais ativas (`Type=wayland|x11`, `Remote=no`), gravando o digest em `/var/lib/kinoite-update-notify/staged-digest` para avisar uma vez por imagem; sem sessão ativa não grava nada e tenta no próximo ciclo.

## Desktop KDE, Navegadores e Terminal

- `files/desktop/etc/fonts/conf.d/64-font-aliases.conf`: define aliases de fontes (`Inter Variable`, `JetBrainsMono Nerd Font`, `FiraCode Nerd Font`) preservando preferências de renderização do usuário no KDE.
- `files/desktop/etc/xdg/kwinrc`: ativa o script KWin `kinoite-window-center` (`[Plugins]`) para novas janelas no Wayland; o posicionamento centralizado nativo (`Placement=Centered`) é o default compilado do KWin e não é repetido aqui.
- `files/desktop/usr/share/kwin/scripts/kinoite-window-center/metadata.json`: registra o manifesto KWin/Script `kinoite-window-center` para o Plasma 6.
- `files/desktop/usr/share/kwin/scripts/kinoite-window-center/contents/code/main.js`: centraliza janelas normais novas na área útil do monitor (`KWin.PlacementArea`) sem reescrever geometria já centralizada, contornando falhas de posicionamento em Wayland.
- `files/desktop/etc/xdg/konsolerc`: define `Kinoite.profile` como padrão, oculta a barra de menus e exibe a barra de abas apenas quando necessária.
- `files/desktop/usr/share/konsole/Kinoite.profile`: configura fonte JetBrainsMono Nerd Font 10.5, espaçamento de linha, margem de 12px, cursor barra vertical estático e barra de rolagem oculta.
- `files/desktop/usr/share/konsole/Kinoite.colorscheme`: define paleta escura Tokyo Night com vidro fosco (`Opacity=0.92`, `Blur=true`).
- `files/shell/usr/share/starship/starship.toml`: configura prompt Starship em duas linhas estilo minimalista com `right_format`, status de erro, duração e linguagens sob demanda.
- `files/shell/usr/share/fastfetch/config.jsonc`: define layout compacto com logo pequeno, ícones Nerd Font e telemetria de hardware (CPU, Dual-GPU, ZRAM, Btrfs), carregado diretamente por `50-shell-prompt.sh` quando o usuário não tiver configuração própria.
- `files/shell/etc/profile.d/50-shell-prompt.sh`: inicializa Starship (`/usr/share/starship/starship.toml`) e exibe Fastfetch (`/usr/share/fastfetch/config.jsonc`) uma única vez por sessão gráfica (marcador `$XDG_RUNTIME_DIR/kinoite-fastfetch-shown`, apagado no logout) fora de terminais embutidos de IDE, sem copiar arquivos para `$HOME`.
- `files/shell/etc/profile.d/60-shell-aliases.sh`: define aliases de terminal, proteção interativa (`cp -i`, `mv -i`, `rm -i`), wrapper `_kinoite_topgrade` (priorizando sempre `/usr/share/topgrade/topgrade.toml`) e atalhos de diagnóstico/manutenção (incluindo `check-kargs`, `gpu-status` e `gpu-watch`).
- `files/shell/usr/share/topgrade/topgrade.toml`: desabilita passos conflitantes (`toolbx`, `tailscale`), usa `bootc = true` (`rpm_ostree = false`, sem senha via `60-bootc-nopasswd`) e execução não interativa (`assume_yes`, `cleanup`, `auto_retry`) no Topgrade, passado sempre via `--config` por `60-shell-aliases.sh`.

## IA, CDI, Periféricos, Virtualização e Nuvem

- `files/rocm/etc/cdi/amdgpu.yaml`: expõe `/dev/kfd`, `/dev/dri/renderD128` e `/dev/dri/card0` com `HSA_OVERRIDE_GFX_VERSION=10.3.0` via CDI `amd.com/gpu`.
- `files/rocm/usr/lib/environment.d/60-rocm.conf`: exporta `HSA_OVERRIDE_GFX_VERSION=10.3.0` para compatibilidade AMD ROCm/HIP na RX 6600 XT (`gfx1032` → `gfx1030`) e ativa `RUSTICL_ENABLE=radeonsi` para OpenCL no host.
- `files/desktop/usr/lib/environment.d/60-desktop.conf`: exporta `LIBVA_DRIVER_NAME=radeonsi`.
- `files/base/usr/lib/udev/rules.d/70-hardware.rules`: aplica `uaccess` aos periféricos USB e interfaces Android ADB/Fastboot (`ff4201`/`ff4203`, incluindo OPPO `22d9`); render nodes já são cobertos pelo upstream (`renderD*` 0666).
- `files/virt/usr/share/user-tmpfiles.d/60-virt-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) em imagens de VMs de usuário (`libvirt` e `gnome-boxes`).
- `files/virt/usr/share/polkit-1/rules.d/60-libvirt.rules`: permite ao grupo `wheel` gerenciar libvirt/KVM localmente sem prompt de senha.
- `files/rclone/usr/lib/systemd/user/rclone@.service`: monta remotos Rclone em `/run/user/%U/cloud/%i` com cache VFS completo, limites de I/O e `EnvironmentFile` herdado diretamente de `/usr/share/rclone/env/%i.env` com override opcional em `~/.config/rclone/env/%i.local.env` (`ConditionUser=!@system`).
- `files/rclone/usr/share/rclone/env/GoogleDrive.env`: configura rate limits (12 TPS), chunks de 64M, lixeira e ocultação de Google Docs.
- `files/rclone/usr/share/rclone/env/OneDrive.env`: configura rate limits (5 TPS), Delta API e chunks de 50M para Microsoft Graph.
- `files/rclone/usr/share/user-tmpfiles.d/60-rclone-btrfs-nocow.conf`: aplica Btrfs NoCOW (`+C`) no cache VFS do Rclone (`~/.cache/rclone`).

## CI/CD e Assinatura

- `.github/workflows/build.yml`: compila `amd`, `cuda` ou `all` via BlueBuild (`build_chunked_oci: true` com `max_layers: 256` para reconstruir camadas a partir do filesystem final mantendo a build anterior como baseline do plano (`rechunk_clear_plan` ausente, preservando digests de camada e reduzindo o download de atualização), `build_opts: --compression-format zstd` (o CLI do BlueBuild expõe `--compression-format` mas não `--compression-level`; passar o nível em `build_opts` aborta o build), opção `use_cache` no `workflow_dispatch`, checagem prévia de `SIGNING_SECRET`, limpeza de disco embutida do BlueBuild via `maximize_build_space: true` e verificação SLSA/Cosign do CLI BlueBuild via `verify_install: true`) e assina com Cosign.
- `.github/workflows/check-updates.yml`: verifica a cada 6 horas se o nome ou digest da imagem base upstream mudou em relação ao GHCR (lê nome/base/versão diretamente das receitas, sem verificar o repositório local; o digest comparado é o da tag resolvida por `skopeo inspect --override-arch amd64`, o mesmo valor que o build grava em `org.opencontainers.image.base.digest`), força rebuild quando a imagem publicada passa de 14 dias (mudanças em receitas/`files/` e repos externos não esperam o próximo digest da base), aplica debounce de 24 horas quando a imagem publicada é recente (digest novo ainda aguarda; imagem ausente dispacha na hora; dispatch manual nunca é debounced), valida alinhamento de kernel (`ostree.linux`) com `ublue-os/akmods-nvidia-open` sem abortar `amd` em falhas transitórias de inspeção (labels de kernel ausentes bloqueiam o dispatch `cuda`: fail-closed), suporta `dry_run` no `workflow_dispatch` e aplica backoff de 4 horas após falhas.
- `.github/workflows/cleanup.yml`: remove versões antigas das imagens mantendo 15 e limpa históricos de runs diariamente em horário off-peak (`17 4 * * *`) mantendo 7 dias e mínimo de 5 runs.
- `.github/dependabot.yml`: verifica semanalmente atualizações das GitHub Actions.
- `cosign.pub`: chave pública embutida para verificação criptográfica das imagens via Bootc.

## Invariantes e Critérios de Software

- É proibido adicionar `nvidia-drm.modeset=1` ou permitir render nodes DRM na GPU secundária NVIDIA.
- É proibido fixar tag ou digest (`@sha256:`) em `base-image` nas receitas: a versão vem de `image-version` e o digest é fixado pelo BlueBuild no build.
- É proibido desativar `sulogin` em modos de resgate ou emergência.
- É proibido adicionar kargs obsoletos ou redundantes (`preempt=full`, `nowatchdog`, `tsc=reliable`, `amd_iommu=on`, `iommu=pt`, `amd_pstate=active`).
- É proibido codificar endereços PCI estáticos (`pci-0000:..`) em regras `udev`, specs CDI ou scripts quando houver detecção por driver.
- É proibido colocar configurações em `/etc/` quando o subsistema suportar `/usr/lib/` ou `/usr/share/` (exceções válidas: `profile.d`, `fonts/conf.d`, `xdg`, `cdi`, `pki/akmods/certs`, `sudoers.d`).
- É proibido fazer downgrade de pacotes base ou usar `type: script` nas receitas quando houver solução declarativa.
- Aplicativos GUI devem ser instalados exclusivamente via Flatpak em `recipes/modules/common-flatpaks.yml` (exceção: `gnome-boxes` RPM para integração direta com libvirt/virgl/SPICE).
- Linguagens, SDKs e CLIs de desenvolvimento devem rodar isolados em contêineres Distrobox ou Podman.
- Configurações padrão devem ser herdadas de `/usr/share/` e `/etc/xdg/` sempre que possível; quando um sandbox (como Flatpak) exigir arquivo em `$HOME`, o projeto provisiona e sobrescreve sempre as configurações locais de forma determinística via `user-tmpfiles.d` (`C+`).
