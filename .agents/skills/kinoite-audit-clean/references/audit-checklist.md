# Checklist Técnico de Auditoria (`kinoite-bluebuild`)

Use esta lista como referência na Fase 2 e valide cada suspeita no host e via `search_web` antes de decidir.

## 1. Systemd, Bootc e Composefs
- **Drop-ins / Workarounds antigos:** conferir se o `bootc` ou `util-linux` do Fedora atual já incorporou o comportamento (ex.: `bootc-update-ca-trust.service`, `bootc-update-crypto-policies.service`, `fstrim.service` com `--listed-in`, `systemd-remount-fs` em composefs).
- **Dependências mortas:** checar `After=`, `Wants=`, `Requires=`, `ExecCondition=` e `ExecStart=` apontando para units ou binários ausentes no host.
- **Múltiplos `ExecStart=` em `oneshot`:** comandos opcionais que podem retornar erro (ex.: `flatpak remote-delete`) devem usar prefixo `ExecStart=-` para não abortar os comandos seguintes.

## 2. Kernel, Sysctl, ZRAM e Btrfs
- **Rede (`sysctl.d`):** comparar com `/usr/lib/sysctl.d/50-default.conf` (`fq_codel` + `cubic`). Evitar tweaks de servidor/datacenter (`bbr` + `fq`, `tcp_mtu_probing=1`) em desktop/Wi-Fi sem justificativa validada.
- **Memória / ZRAM:** validar se `vm.swappiness` está calibrado para a RAM da estação (64 GB) e manter `vm.page-cluster=0` para ZRAM.
- **Btrfs:** confirmar suporte do kernel para knobs em `/sys/fs/btrfs/*/allocation/data/` (`dynamic_reclaim`, `periodic_reclaim` no kernel >= 6.11) e opções de montagem (`discard=async`, `space_cache=v2`).

## 3. GPU, Vulkan, Wayland e Navegadores
- **Vulkan Loader:** nunca usar `VK_DRIVER_FILES` exclusivo `x86_64` globalmente (quebra 32-bit/Proton e `lavapipe`). Preferir `VK_LOADER_DRIVERS_DISABLE` na camada específica quando necessário isolar uma GPU secundária.
- **NVIDIA Headless:** validar em `/proc/driver/nvidia/params` e `/usr/lib/modprobe.d/nvidia.conf` o que o driver `nvidia-open` / `akmods` já define por padrão antes de adicionar `options nvidia` extras.
- **Navegadores:** evitar sobrescrever configs do usuário com `user-tmpfiles.d` (`C+`) usando flags experimentais (`--ignore-gpu-blocklist`, `--enable-zero-copy`, flags VA-API obsoletas).

## 4. Scripts, Regras Udev e Pacotes RPM
- **Consumidores reais:** confirmar via `grep` e inspeção do sistema se scripts em `/usr/bin/`, hooks `system-sleep/`, scripts KWin e symlinks `udev` têm consumidores ativos e não duplicam recursos nativos do KDE/Fedora.
- **Pacotes órfãos:** ao remover um script utilitário, auditar `recipes/modules/*.yml` em busca de dependências RPM instaladas apenas para ele.
