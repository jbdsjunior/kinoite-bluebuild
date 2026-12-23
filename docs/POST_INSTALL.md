# Runbook de Instalação e Operação (`kinoite-amd` / `kinoite-cuda`)

Particionamento LUKS2/Btrfs, desbloqueio TPM 2.0, manutenção e montagens Rclone.

## 1. Transição para a imagem customizada (`bootc`)

A partir de uma instalação limpa do Fedora Kinoite upstream, em duas etapas:

1. **Bootstrap:** a instalação upstream não tem as chaves do repositório no GHCR nem a política de assinatura. O primeiro switch baixa a imagem e provisiona as chaves públicas Cosign (`/etc/pki/containers/kinoite-*.pub`), a política (`/etc/containers/policy.json`) e os registros (`/etc/containers/registries.d/`), gerados na imagem pelo módulo `signing` do BlueBuild e não versionados neste repo.
2. **Assinatura obrigatória:** após reiniciar na imagem customizada, `--enforce-container-sigpolicy` trava o deployment no modo assinado (`ostree-image-signed`), exigindo assinatura Cosign válida nas atualizações seguintes.

```bash
# Etapa 1: transição inicial no Fedora upstream

# Estação AMD pura:
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest

# OU estação com NVIDIA CUDA headless (AMD display + NVIDIA compute):
sudo bootc switch ghcr.io/jbdsjunior/kinoite-cuda:latest

systemctl reboot

# Etapa 2: assinatura obrigatória (após o boot na imagem customizada)

# Estação AMD pura:
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest

# OU estação com NVIDIA CUDA headless:
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-cuda:latest
```

Após a Etapa 2, reinicie e confirme com `sudo bootc status` (deployment em modo assinado). Não adie a Etapa 2: o timer de updates roda desde o primeiro boot (~1 min), embora a política embarcada já exija assinatura para este repositório.

Confira os kernel args com `rpm-ostree kargs`: no `kinoite-cuda`, `/usr/lib/bootc/kargs.d/` mantém `nouveau` e `nvidia-drm` bloqueados e preserva o isolamento headless da RTX 3080 Ti.

### 1.1 Chave MOK (`kinoite-cuda` com Secure Boot)

Com UEFI Secure Boot ativo, os módulos NVIDIA (`nvidia.ko`, `nvidia-uvm.ko`) exigem o certificado MOK do build. Confira antes com `mokutil --sb-state`: o Secure Boot precisa estar habilitado no firmware — com ele desligado, o enrollment é inútil (habilite o Secure Boot ou siga sem ele, caso em que os módulos carregam sem assinatura). Sem o MOK inscrito, `nvidia.ko` falha ao carregar e a geração do CDI (`nvidia-cdi-refresh`) também; sintoma em `journalctl -u nvidia-cdi-refresh`.

1. **Importar o certificado (só no primeiro setup):**
   ```bash
   sudo mokutil --import /etc/pki/akmods/certs/akmods-ublue.der
   ```
   Defina uma senha temporária só para autorizar o cadastro na reinicialização.

2. **Confirmar no MOK Manager (UEFI):**
   - Reinicie (`systemctl reboot`); a tela do MOK Manager aparece antes do boot.
   - Selecione **Enroll MOK** -> **Continue** -> **Yes**, digite a senha da etapa 1 e confirme com **Reboot**.

3. **Após a inscrição:** o certificado fica na NVRAM da placa-mãe; updates de imagem/kernel não pedem nova confirmação. Verificação: `nvidia-smi`.

## 2. Instalação e desbloqueio TPM 2.0 (PCR 7 + 14)

### 2.1 Particionamento

No instalador do Fedora (Anaconda), use o particionamento automático ou personalizado com **"Criptografar meus dados"** (LUKS2) ativado. Não crie swap em disco; o sistema provisiona ZRAM `zstd` de 50% da RAM (até 32 GB) via `60-zram.conf`.

### 2.2 Desbloqueio TPM 2.0 (fTPM + PIN opcional)

Execute o provisionamento integrado (a partição LUKS raiz é detectada automaticamente):

```bash
# Interativo (pergunta se deseja PIN):
sudo kinoite-setup-tpm

# Com PIN:
sudo kinoite-setup-tpm --pin

# Sem PIN (só a chave de hardware fTPM bound a PCR 7 + 14):
sudo kinoite-setup-tpm --no-pin
```

Opcional: `sudo kinoite-setup-tpm /dev/nvme0n1p3 --pin` especifica o dispositivo; `--skip-recovery-key` pula a geração da chave de recuperação offline (passo 2/4 padrão).

Com `--pin`, o disco só descriptografa após digitar o PIN no boot. Com `--no-pin`, o fTPM descriptografa automaticamente em ~1s. Nos dois modos, PCR 7 + 14 verificam firmware e bootloader, impedindo acesso se o NVMe for removido fisicamente.

Se atualizar o firmware UEFI ou inscrever novas chaves MOK, digite a senha manual no primeiro boot e re-execute o comando (`--pin` ou `--no-pin`); ele recria o slot TPM de forma idempotente.

## 3. Atalhos de operação e manutenção

Atalhos no terminal (`files/shell/etc/profile.d/60-shell-aliases.sh`, lista completa no arquivo):

- **Manutenção:** `update` / `update-all` / `topgrade` (Topgrade com `/usr/share/topgrade/topgrade.toml`), `sysup` (`sudo bootc upgrade`), `rollback` (`sudo bootc rollback` — pede senha; fora do NOPASSWD), `reload-profile`.
- **Bootc/ostree:** `pending-updates` / `status-bootc` (`sudo bootc status`, sem senha via sudoers; mostra o deployment staged aguardando reboot), `status-bootc-update` (timer), `kargs` / `kargs-edit` (alteração exige reboot), `config-diff`, `status-ostree`.
- **Diagnóstico:** `status-fw`, `status-dns`, `status-tailscale`, `status-flatpak-system`, `status-flatpak-user`, `status-rclone` / `logs-rclone` / `restart-rclone`.
- **Containers:** `podman-ps`, `podman-cleanup`, `distrobox-list`.
- **GPU (só `kinoite-cuda`):** `gpu-status`, `gpu-watch`.
- `setup-tpm`: `sudo kinoite-setup-tpm`.
- `git-credential-libsecret` está instalado; ative o helper com `git config --global credential.helper libsecret`.

## 4. IA local e contêineres ROCm / CUDA (CDI)

A estação suporta aceleração na **RX 6600 XT** (variante `kinoite-amd` e base desktop da `kinoite-cuda`) e computação dedicada na **RTX 3080 Ti** (variante `kinoite-cuda`):

1. **Host (`llamafile`, `llama.cpp`, GGUF) via Vulkan 1.4 (`radv` na RX 6600 XT):**
   ```bash
   ./seu-modelo.llamafile --gpu vulkan -ngl 99
   ```
   Em geral executa sem ajustes de SELinux; se houver denial, investigue com `ausearch -m avc -ts recent`.

2. **Contêineres AMD ROCm/HIP (Ollama, PyTorch) via CDI (`/etc/cdi/amdgpu.yaml`):**
   ```bash
   podman run -d --device amd.com/gpu=all --ipc=host -v ollama:/root/.ollama:Z -p 11434:11434 --name ollama docker.io/ollama/ollama:rocm
   ```

3. **Contêineres NVIDIA CUDA na RTX 3080 Ti (`kinoite-cuda`) via CDI (`nvidia.com/gpu=all`):**
   ```bash
   # Ollama na GPU NVIDIA dedicada (Wayland/KDE permanecem na AMD):
   podman run -d --device nvidia.com/gpu=all --security-opt=label=disable \
     -v ollama:/root/.ollama -p 11434:11434 --name ollama-cuda docker.io/ollama/ollama:latest

   # PyTorch / vLLM (cache JIT CUDA em `~/.nv/ComputeCache`, 2 GiB NoCOW):
   podman run --rm -it --device nvidia.com/gpu=all --security-opt=label=disable \
     -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
     nvcr.io/nvidia/pytorch:25.02-py3
   ```

Pré-requisito: a spec CDI NVIDIA é gerada em runtime por `nvidia-cdi-refresh` (habilitado na imagem) em `/run/cdi/nvidia.yaml`; confirme com `ls /run/cdi` antes do `podman run`. Sem ela (ex.: MOK não inscrito), `nvidia.com/gpu=all` não é encontrado.

## 5. Montagens FUSE de nuvem (Rclone)

Os remotes montam fora da home em `/run/user/$UID/cloud/<Remote>`, com cache VFS persistente em `~/.cache/rclone` (`0700`, NoCOW `+C`):

```bash
# 1. Configurar remotes (ex: GoogleDrive ou OneDrive)
rclone config

# 2. Ativar e iniciar o serviço do usuário
systemctl --user enable --now rclone@GoogleDrive.service
systemctl --user enable --now rclone@OneDrive.service

# 3. Reconectar caso o token expire
rclone config reconnect GoogleDrive:
```

Os diretórios montados ficam em `/run/user/` (excluídos do indexador Baloo) e o `rclone@.service` bloqueia diretórios `.Trash-*` e `.Trash` na montagem.

## 6. Rollback e recuperação

```bash
# Reverter para o deployment anterior
sudo bootc rollback
systemctl reboot

# Reverter para o Fedora Kinoite upstream oficial
sudo bootc switch quay.io/fedora/fedora-kinoite:latest

# Logs da atualização automática em background
journalctl -u bootc-fetch-apply-updates.service -n 50 --no-pager
```

## 7. Senha do GRUB e do root

Para impedir edição da linha do kernel (`init=/bin/bash` ou parâmetros não autorizados) por quem tem acesso físico, defina as duas senhas:

`/boot` é montado somente-leitura na imagem (`ro` no `fstab`); `grub2-setpassword` precisa de `/boot` gravável — monte temporariamente com `sudo mount -o remount,rw /boot` (e volte a `ro` ao terminar) ou defina a senha do GRUB pelo firmware.

1. **Senha do GRUB:**
   ```bash
   sudo grub2-setpassword
   ```
   O GRUB inicializa normalmente, mas exige usuário `root` e a senha definida se alguém pressionar `e` para editar os parâmetros de boot.

2. **Senha do root (`sulogin`):**
   ```bash
   sudo passwd root
   ```
   Se o sistema entrar em modo `emergency` ou `rescue` (ex.: falha crítica de disco), o shell de manutenção exige a senha do root.

## 8. Comportamentos padrão da imagem

Padrões aplicados pela imagem, sem ação no pós-instalação. Úteis antes de depurar comportamento inesperado:

| Área | Padrão aplicado | Como reverter |
| :--- | :--- | :--- |
| DNS | `systemd-resolved` com Control D P2 (malware/ads) + `DNSOverTLS=opportunistic` (compatível com Tailscale MagicDNS), DNSSEC desativado; em tailnets com **Override local DNS** ativo o `tailscale0` (`Default Route`) sombreia o servidor global — desative essa opção (mantendo o split DNS `~ts.net`) para usar Control D nas consultas gerais | `sudo ln -sf /dev/null /etc/systemd/resolved.conf.d/60-dns.conf` + `sudo systemctl restart systemd-resolved` |
| Firewall | Zona `tailscale` (target `ACCEPT`) para a interface `tailscale0` | `sudo firewall-cmd --permanent --delete-zone=tailscale` |
| Atualizações | `bootc upgrade` após 1 min do boot e a cada 1 hora, Flatpak a cada 6 horas (`nm-online`), deixando o SO **staged** | `sudo systemctl edit bootc-fetch-apply-updates.timer` ou `bootc-fetch-apply-updates.service` |
| `fstab` / `bootc` | `bootc-fstab-daemon-reload.service` executa `systemctl daemon-reload` após `bootc-fstab-edit.service` quando `/etc/fstab` é regravado no boot | `sudo systemctl disable --now bootc-fstab-daemon-reload.service` |
| KDE | Centralização de novas janelas (script `kinoite-window-center` em `kwinrc`), Konsole translúcido (`Kinoite.profile`) e módulo KDED `browserintegrationflatpakintegrator` desativado (`kded5rc`, sem diretórios de navegadores Flatpak não usados em `~/.var/app`) | Preferências do sistema (configuração de usuário prevalece sobre `/etc/xdg`) |
| GRUB | Menu oculto com espera invisível de 1s (`Esc`/`F4`/`F8` abre o menu), instalado em `/boot/grub2/custom.cfg` pelo `kinoite-grub-menu.service`; `systemd.show_status=error` suprime linhas `[ OK ]` entre Plymouth e login | `sudo mount -o remount,rw /boot && sudo grub2-editenv - set menu_auto_hide=0 && sudo mount -o remount,ro /boot` (ou remover `/boot/grub2/custom.cfg`) |

No primeiro boot após o deploy da imagem que adiciona o `kinoite-grub-menu.service`, o serviço grava o `custom.cfg` e o menu fica oculto a partir do boot seguinte (instalações novas usam o drop-in `12-kinoite-menu-hidden.cfg` desde o primeiro boot).

### 8.1 Detecção de GPUs

A imagem não depende de endereços PCI estáticos: permissões DRM são resolvidas pelo driver (`amdgpu`), e o CDI AMD assume a AMD como primeira GPU (invariante do perfil headless, no qual `nvidia-drm` está bloqueado):

| Elemento | Mecanismo | Arquivo |
| :--- | :--- | :--- |
| Permissões DRM | Upstream (`50-udev-default.rules`: `renderD*` 0666); `70-hardware.rules` concede `uaccess` apenas a periféricos USB/Android | [`files/base/usr/lib/udev/rules.d/70-hardware.rules`](../files/base/usr/lib/udev/rules.d/70-hardware.rules) |
| CDI AMD (ROCm/HIP) | Estático por desenho do perfil: `/dev/dri/renderD128`, `/dev/dri/card0` e `/dev/kfd` (CDI não aceita symlink `hostPath`) | [`files/rocm/etc/cdi/amdgpu.yaml`](../files/rocm/etc/cdi/amdgpu.yaml) |

### 8.2 UEFI/BIOS e energia (X570 + Ryzen 9 5950X + RTX 3080 Ti)

Checklist de BIOS recomendado:

- `Power Supply Idle Control` = **`Typical Current Idle`** (*Advanced → AMD CBS → CPU Common Options*); usar PBO/Curve Optimizer com cuidado, evitando offsets negativos agressivos nos núcleos principais.
- `Above 4G Decoding` = **`Enabled`** e `Re-Size BAR Support` = **`Auto`/`Enabled`** (BAR1 de 16 GiB na RTX 3080 Ti).
- `Global C-state Control`, `CPPC` e `CPPC Preferred Cores` = **`Enabled`**, para o `amd-pstate-epp` ter o `_CPC` que o kernel exige.
- Verificação no host: `cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver` deve retornar `amd-pstate-epp`. Sem `CPPC` na UEFI, o kernel registra `amd_pstate: the _CPC object is not present` no journal e nenhum driver cpufreq sobe; confirme também que `nvidia-smi` lista a RTX 3080 Ti e que a barra ReBAR aparece em `lspci -v`.
- Limite de potência NVIDIA: `nvidia-power-limit.service` aplica `200 W` (`nvidia-smi -pl 200`) no boot e após suspensão/hibernação; se o `nvidia-smi` falhar, a unit fica `failed` visível em `systemctl --failed`. Para verificar ou sobrescrever localmente:
  ```bash
  nvidia-smi -q -d POWER | grep -E "Power Limit|Default Power Limit"
  systemctl status nvidia-power-limit.service
  sudo systemctl edit nvidia-power-limit.service
  ```
- Perfil de energia no KDE: prefira **Equilibrado (`balanced`)** no dia a dia, em vez de *Desempenho* (`throughput-performance`), que mantém `dirty_bytes` elevados no cache Btrfs e `min_perf_pct` constantes.

### 8.3 Troubleshooting por sintoma

| Sintoma | Verificação |
| :--- | :--- |
| GPU NVIDIA invisível (`nvidia-smi` vazio) | Secure Boot/MOK (§1.1): `mokutil --sb-state`, `journalctl -u nvidia-cdi-refresh` |
| Desbloqueio TPM não acontece | Re-execute `sudo kinoite-setup-tpm --pin` (§2.2) após atualizar firmware/MOK; o token é confirmado no header LUKS2 |
| `--device amd.com/gpu=all` / `nvidia.com/gpu=all` not found | CDI gerado? `ls /run/cdi` (AMD: imagem; NVIDIA: `nvidia-cdi-refresh`) |
| Update de SO não aplicou | Fica **staged**: reinicie (`pending-updates` para conferir) |
| AppImage aborta com "AppImages require FUSE to run" | A imagem já traz FUSE2 (`rpm -q fuse fuse-libs`, `ldconfig -p \| grep libfuse.so.2`, `ls -l /usr/bin/fusermount` deve estar `-rwsr-xr-x`); se o binário ainda reclamar, rode com `./app.AppImage --appimage-extract-and-run` |
| Remote Rclone não monta | Token expirado: reconecte o remote (§5) |

## 9. Ruído conhecido de log (upstream)

Mensagens benignas no `journalctl`, sem regressão do projeto:

- **`systemd-remount-fs.service`** — `overlay: No changes allowed in reconfigure` no composefs. O root é `ro` por design e rejeita remount; o drop-in `60-composefs.conf` (`ConditionPathIsReadWrite=/`) evita a falha. Referências: [Bugzilla 2348934](https://bugzilla.redhat.com/show_bug.cgi?id=2348934) e [bootc #971](https://github.com/bootc-dev/bootc/issues/971).
- **`grub-boot-success.timer`** — timer de usuário do `grub2-tools` que tenta gravar `boot_success` em `/boot/grub2/grubenv`, inviável com `/boot` `ro` no bootc. O timer é mascarado por `common-systemd.yml`; o rollback é responsabilidade do bootc/bootupd. Referência: [Silverblue #625](https://github.com/fedora-silverblue/issue-tracker/issues/625).
- **`systemd-tmpfiles`** — `"/home"`, `"/srv"` e `"/root"`: "already exists and is not a directory", além de `fchmod() of / failed: Read-only file system`: `/home` é symlink para `/var/home`, `/srv` e `/root` já vêm da imagem como diretórios não gerenciáveis pelo tmpfiles e `/` é `ro` no composefs.
- **udev no initramfs** — `Failed to resolve group 'lp'/'disk'/'kvm'`: o initramfs do dracut usa um `/etc/group` mínimo; as regras ignoram os grupos ausentes.
- **`smartd`** — `Device: /dev/sda [SAT], no ATA CHECK POWER STATUS support`: o HDD não suporta o comando; o `-n standby` é ignorado e o smartd segue ativo.
- **IBus** — `Two services allocated for the same bus name org.freedesktop.IBus`: conflito de ativação D-Bus entre serviços de sessão; inofensivo.
- **`tailscaled`** — `PollNetMap: unexpected EOF` e `logtail: ... 429`: reconexão/limite transitório do control plane.
- **`KSplash`** — `dbus-:1.3-org.kde.KSplash@0.service: Failed with result 'exit-code'` uma vez por login (presente em todos os boots verificados); serviço transitório do splash screen do KDE — a sessão abre normalmente logo em seguida, sem relação com o projeto.
