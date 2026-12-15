# Runbook de Instalação e Operação (`kinoite-amd` / `kinoite-cuda`)

Guia operacional para particionamento LUKS2/Btrfs, desbloqueio seguro TPM 2.0, manutenção e montagens Rclone.

---

## 1. Transição para a Imagem Customizada (`bootc`)

A transição a partir de uma instalação limpa do Fedora Kinoite upstream segue um protocolo de **duas etapas**:

1. **Bootstrap inicial (sem imposição de política prévia):** A instalação limpa do Fedora Kinoite upstream ainda não possui as chaves públicas do seu repositório no GHCR nem a política de verificação configurada. O primeiro switch baixa a imagem OCI customizada e provisiona as chaves públicas Cosign (`/etc/pki/containers/kinoite-*.pub`), a política de contêineres (`/etc/containers/policy.json`) e os registros (`/etc/containers/registries.d/`) — artefatos gerados na imagem pelo módulo `signing` do BlueBuild, não versionados neste repositório.
2. **Imposição criptográfica estrita (pós-boot):** Após reiniciar na imagem customizada, o sistema já dispõe das chaves e da política. O comando com `--enforce-container-sigpolicy` trava o deployment no modo assinado (`ostree-image-signed`), exigindo assinatura Cosign válida em qualquer atualização subsequente.

```bash
# --- Etapa 1: Transição inicial no Fedora upstream ---

# Para estação AMD pura:
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest

# OU para estação com NVIDIA CUDA headless (AMD display + NVIDIA compute):
sudo bootc switch ghcr.io/jbdsjunior/kinoite-cuda:latest

systemctl reboot

# --- Etapa 2: Ativação da assinatura estrita (executar após boot na imagem) ---

# Para estação AMD pura:
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest

# OU para estação com NVIDIA CUDA headless:
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-cuda:latest
```

Após a Etapa 2, reinicie e confirme com `sudo bootc status` (deployment em modo assinado). Não adie a Etapa 2: o timer de updates já está ativo na imagem (primeiro ciclo ~15 min após o boot), embora a política embarcada já exija assinatura para este repositório.

> [!TIP]
> **Confira os kernel args após o switch:** o `bootc switch` nem sempre aplica `/usr/lib/bootc/kargs.d` de imediato. Rode `check-kargs` (ou `kinoite-check-kargs`); se faltar algum, o próprio comando imprime o `sudo rpm-ostree kargs --append=...` e reinicie. No `kinoite-cuda` isso é obrigatório para manter `nouveau` e `nvidia-drm` bloqueados e preservar o isolamento headless da RTX 3080 Ti.

### 1.1 Inscrição e Permanência da Chave MOK (`kinoite-cuda` com Secure Boot)

Ao utilizar a imagem CUDA (`kinoite-cuda`) em placas-mãe com **UEFI Secure Boot ativo**, os módulos do driver proprietário NVIDIA (`nvidia.ko`, `nvidia-uvm.ko`) exigem a inscrição do certificado Machine Owner Key (MOK) do build. Confira antes com `mokutil --sb-state`: o Secure Boot precisa estar **habilitado** no firmware — com ele desligado, o enrollment é inútil (habilite o Secure Boot ou siga sem ele, caso em que os módulos carregam sem assinatura). Sem o MOK inscrito, `nvidia.ko` falha ao carregar e a geração do CDI (`nvidia-cdi-refresh`) também — sintoma visível em `journalctl -u nvidia-cdi-refresh`:

1. **Importar o Certificado MOK no Host (Apenas no Primeiro Setup):**
   ```bash
   sudo mokutil --import /etc/pki/akmods/certs/akmods-ublue.der
   ```
   *Defina uma senha temporária de sua escolha apenas para autorizar o cadastro na reinicialização.*

2. **Confirmar na Tela Azul do MOK Manager (UEFI):**
   * Reinicie o computador (`systemctl reboot`).
   * A tela azul do **MOK Manager** aparecerá antes do boot.
   * Selecione **Enroll MOK** -> **Continue** -> **Yes** -> digite a senha da etapa 1 e confirme com **Reboot**.

3. **Permanência no Hardware:**
   * O certificado fica gravado na NVRAM protegida da placa-mãe de forma permanente. Atualizações de imagem ou kernel não solicitam nova confirmação.
   * Verificação: `nvidia-smi`.

---

## 2. Instalação e Desbloqueio TPM 2.0 (PCR 7 + 14)

### 2.1 Particionamento Recomendado

No instalador do Fedora (Anaconda), selecione o particionamento automático ou personalizado com a opção **"Criptografar meus dados"** (LUKS2) ativada.
Não crie partição de swap em disco; o sistema provisiona automaticamente **ZRAM `zstd` de 50% da RAM (até 32 GB)** via `60-zram.conf`.

### 2.2 Configurar Desbloqueio Seguro TPM 2.0 (Dois Fatores: Hardware fTPM + PIN)

Execute o utilitário integrado de provisionamento (a partição LUKS raiz é detectada automaticamente):

```bash
# Provisionamento interativo (pergunta se deseja cadastrar PIN de segurança):
sudo kinoite-setup-tpm

# Ou defina explicitamente com PIN (Recomendado - 2 Fatores: Hardware fTPM + PIN):
sudo kinoite-setup-tpm --pin

# Modo desatendido sem PIN (apenas chave de hardware fTPM bound a PCR 7 + 14):
sudo kinoite-setup-tpm --no-pin
```

*(Opcional: caso queira especificar explicitamente um dispositivo, utilize `sudo kinoite-setup-tpm /dev/nvme0n1p3 --pin`. Para pular a geração da chave de recuperação offline (passo 2/4 padrão), use `--skip-recovery-key`.)*

> [!TIP]
> **Proteção Física de Dois Fatores (PIN + PCR 7/14):** Com a opção `--pin`, o disco só é descriptografado pelo TPM se o usuário digitar o PIN no teclado durante a inicialização. Com `--no-pin`, o fTPM descriptografa o disco automaticamente em ~1s mantendo a tela de login padrão do usuário. Em ambos os modos, a integridade do firmware e bootloader é verificada via PCR 7 + 14, impedindo acesso a dados se o NVMe for fisicamente removido.

> [!NOTE]
> **Pós-Atualização de Firmware (UEFI) ou Chave MOK:** Se atualizar o firmware da placa-mãe ou inscrever novas chaves MOK, digite a senha manual no primeiro boot e re-execute o comando (`sudo kinoite-setup-tpm --pin` ou `--no-pin`), que recria o slot TPM de forma idempotente.

---

## 3. Atalhos de Operação e Manutenção

Atalhos disponíveis no terminal (`files/shell/etc/profile.d/60-shell-aliases.sh`, lista completa no arquivo):
- **Manutenção:** `update` / `update-all` / `topgrade` (Topgrade com `/usr/share/topgrade/topgrade.toml`), `sysup` (`sudo bootc upgrade`), `rollback` (`sudo bootc rollback` — pede senha; fora do NOPASSWD), `reload-profile`.
- **Bootc/ostree:** `check-kargs` (`kinoite-check-kargs`; compara `/usr/lib/bootc/kargs.d` com `rpm-ostree kargs` e imprime o comando de correção), `pending-updates` / `status-bootc` (`sudo bootc status`, sem senha via sudoers; mostra deployment staged aguardando reboot), `status-bootc-update` (timer), `kargs` / `kargs-edit` (alteração exige reboot), `config-diff`, `status-ostree`.
- **Diagnóstico:** `status-fw`, `status-dns`, `status-tailscale`, `status-flatpak-system`, `status-flatpak-user`, `status-rclone` / `logs-rclone` / `restart-rclone`.
- **Containers:** `podman-ps`, `podman-cleanup`, `distrobox-list`.
- **GPU (só `kinoite-cuda`):** `gpu-status`, `gpu-watch`.
- `setup-tpm`: `sudo kinoite-setup-tpm`.
- `git-credential-libsecret` está instalado; ative o helper com `git config --global credential.helper libsecret`.

---

## 4. IA Local e Contêineres ROCm / CUDA (CDI)

A estação suporta aceleração na **RX 6600 XT** (variante `kinoite-amd` e base desktop da `kinoite-cuda`) e computação dedicada na **RTX 3080 Ti** (variante `kinoite-cuda`):

1. **Host (`llamafile`, `llama.cpp`, GGUF) via Vulkan 1.4 (`radv` na RX 6600 XT):**
   ```bash
   ./seu-modelo.llamafile --gpu vulkan -ngl 99
   ```
   *(Em geral executa sem ajustes de SELinux; se houver denial, investigue com `ausearch -m avc -ts recent`.)*

2. **Contêineres AMD ROCm/HIP (Ollama, PyTorch) via CDI (`/etc/cdi/amdgpu.yaml`):**
   ```bash
   podman run -d --device amd.com/gpu=all --ipc=host -v ollama:/root/.ollama:Z -p 11434:11434 --name ollama docker.io/ollama/ollama:rocm
   ```

3. **Contêineres NVIDIA CUDA na RTX 3080 Ti (`kinoite-cuda`) via CDI (`nvidia.com/gpu=all`):**
   ```bash
   # Ollama em GPU dedicada NVIDIA (preservando Wayland/KDE 100% na AMD):
   podman run -d --device nvidia.com/gpu=all --security-opt=label=disable \
     -v ollama:/root/.ollama -p 11434:11434 --name ollama-cuda docker.io/ollama/ollama:latest

   # PyTorch / vLLM com alocação fragment-free e cache JIT ampliado (2 GiB NoCOW):
   podman run --rm -it --device nvidia.com/gpu=all --security-opt=label=disable \
     -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
     nvcr.io/nvidia/pytorch:25.02-py3
   ```

   > Pré-requisito: a spec CDI NVIDIA é gerada em runtime por `nvidia-cdi-refresh` (habilitado na imagem) em `/run/cdi/nvidia.yaml`; confirme com `ls /run/cdi` antes do `podman run`. Sem ela (ex.: MOK não inscrito), o dispositivo `nvidia.com/gpu=all` não é encontrado.

---

## 5. Montagens FUSE de Nuvem (Rclone)

Os remotes montam automaticamente fora da home em `/run/user/$UID/cloud/<Remote>` com cache VFS persistente em `~/.cache/rclone` (`0700`, NoCOW `+C`):

```bash
# 1. Configurar remotes (ex: GoogleDrive ou OneDrive)
rclone config

# 2. Ativar e iniciar serviço do usuário
systemctl --user enable --now rclone@GoogleDrive.service
systemctl --user enable --now rclone@OneDrive.service

# 3. Reconectar caso o token expire
rclone config reconnect GoogleDrive:
```

- **Higiene:** Os diretórios remotos são montados em `/run/user/` (excluídos do indexador Baloo) e o `rclone@.service` bloqueia diretórios `.Trash-*` e `.Trash` na montagem.

---

## 6. Rollback e Recuperação de Emergência

```bash
# Reverter para a imagem do deployment anterior
sudo bootc rollback
systemctl reboot

# Reverter para o Fedora Kinoite upstream oficial
sudo bootc switch quay.io/fedora-ostree-desktops/kinoite:45

# Inspecionar logs de atualização automática em background
journalctl -u bootc-fetch-apply-updates.service -n 50 --no-pager
```

---

## 7. Segurança de Bootloader e Console (Zero Unauthenticated Recovery)

Para garantir que terceiros com acesso físico não possam editar a linha do kernel (`init=/bin/bash` ou parâmetros não autorizados):

> [!CAUTION]
> `/boot` é montado somente-leitura na imagem (`ro` no `fstab`); `grub2-setpassword` precisa de `/boot` gravável — monte temporariamente com `sudo mount -o remount,rw /boot` (e volte a `ro` ao terminar) ou defina a senha do GRUB pelo firmware.

1. **Configurar Senha de Proteção no GRUB:**
   ```bash
   sudo grub2-setpassword
   ```
   *Efeito:* O GRUB continuará inicializando o sistema normalmente, mas exigirá o usuário `root` e a senha definida caso alguém pressione a tecla `e` para editar os parâmetros de boot.

2. **Garantir Credencial de Emergência (`sulogin`):**
   ```bash
   sudo passwd root
   ```
   *Efeito:* Garante que, se o sistema entrar em modo `emergency` ou `rescue` (por exemplo, após falha crítica de disco), o shell de manutenção só possa ser acessado mediante digitação de senha, alinhado ao padrão de segurança física *Zero Unauthenticated Recovery*.

---

## 8. Comportamentos Padrão da Imagem (o que muda em relação ao Fedora upstream)

Estes padrões são aplicados pela própria imagem e não exigem ação no pós-instalação — mas você precisa conhecê-los antes de depurar um comportamento inesperado.

| Área | Padrão aplicado | Como reverter |
| :--- | :--- | :--- |
| DNS | `systemd-resolved` com Control D P2 (bloqueio de malware/ads) + `DNSOverTLS=opportunistic` (compatível com Tailscale MagicDNS), DNSSEC desativado de propósito | Drop-in vazio em `/etc/systemd/resolved.conf.d/60-dns.conf` (sobrescreve o de `/usr/lib/`) + `sudo systemctl restart systemd-resolved` |
| Firewall | Zona `tailscale` (target `ACCEPT`) para a interface `tailscale0` | `sudo firewall-cmd --permanent --delete-zone=tailscale` |
| Atualizações | `bootc upgrade` e Flatpak (sistema e usuário) a cada 6 horas (`10m`–`15m` após boot/login, com jitter), aguardando rede online (`nm-online`); SO fica **staged** — reinicie para aplicar (`pending-updates` mostra o staged) e um `notify-send` avisa a sessão gráfica uma vez por imagem staged | `sudo systemctl edit bootc-fetch-apply-updates.timer` (intervalo) ou `sudo systemctl edit bootc-fetch-apply-updates.service` (remover o `ExecStartPost` de aviso) |
| `fstab` / `bootc` | `bootc-fstab-daemon-reload.service` executa `systemctl daemon-reload` após `bootc-fstab-edit.service` quando `/etc/fstab` é regravado no boot | `sudo systemctl disable --now bootc-fstab-daemon-reload.service` |
| Btrfs | `kinoite-btrfs-compression.service` aplica `compression=zstd:1` nas subvolumes sob `/var` no boot (o `compress=` do `/etc/fstab` é ignorado porque o ostree monta o Btrfs antes); só dados novos são comprimidos — conferir com `btrfs property get /var compression` e `filefrag -v` em um arquivo novo (`flags: encoded`) | `sudo btrfs property set /var compression ""` (e `/var/home`) + `sudo systemctl mask kinoite-btrfs-compression.service` |
| KDE | Centralização de novas janelas (`Placement=Centered` + script `kinoite-window-center` em `kwinrc`) e Konsole translúcido (`Kinoite.profile`) | Preferências do sistema (configuração de usuário prevalece sobre `/etc/xdg`) |

### 8.1 Detecção Dinâmica de GPUs (Agnóstica a Slot PCI)

A imagem não depende de endereços PCI estáticos: permissões DRM são resolvidas dinamicamente pelo driver (`amdgpu`), e o CDI AMD assume a AMD como primeira GPU (invariante do perfil headless, no qual `nvidia-drm` está bloqueado):

| Elemento | Mecanismo | Arquivo |
| :--- | :--- | :--- |
| Permissões DRM | Upstream (`50-udev-default.rules`: `renderD*` 0666); `70-hardware.rules` concede `uaccess` apenas a periféricos USB/Android | [`files/base/usr/lib/udev/rules.d/70-hardware.rules`](../files/base/usr/lib/udev/rules.d/70-hardware.rules) |
| CDI AMD (ROCm/HIP) | Estático por desenho do perfil: `/dev/dri/renderD128`, `/dev/dri/card0` e `/dev/kfd` (CDI não aceita symlink `hostPath`) | [`files/rocm/etc/cdi/amdgpu.yaml`](../files/rocm/etc/cdi/amdgpu.yaml) |

### 8.2 Estabilidade UEFI/BIOS e Energia (AMD X570 + Ryzen 9 5950X + RTX 3080 Ti)

- **Checklist UEFI/BIOS recomendado (X570 + Zen 3 + Dual-GPU):**
  - `Power Supply Idle Control` = **`Typical Current Idle`** (*Advanced → AMD CBS → CPU Common Options*), evitando quedas de tensão em estados C6 de baixa corrente no Linux sem penalizar o *single-core boost*. Caso utilize PBO / Curve Optimizer, evite *offsets* negativos agressivos nos núcleos principais.
  - `Above 4G Decoding` = **`Enabled`** e `Re-Size BAR Support` = **`Auto`/`Enabled`**, garantindo abertura BAR1 completa de 16 GiB na RTX 3080 Ti.
  - `Global C-state Control` = **`Enabled`**, `CPPC` = **`Enabled`** e `CPPC Preferred Cores` = **`Enabled`**, permitindo o escalonamento fino via `amd-pstate-epp`.
  - **Verificação no host:** `cat /proc/driver/nvidia/params | grep EnableResizableBar` deve retornar `1`; `cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver` deve retornar `amd-pstate-epp`. Sem `CPPC` na UEFI o kernel registra `amd_pstate: the _CPC object is not present` e não cria políticas de frequência (nenhum diretório `cpufreq/policy*`), deixando o CPU sem governador gerenciável.
- **Limite de Potência NVIDIA (`nvidia-power-limit.service` + `nvidia-power-limit-resume.service`):** aplica automaticamente `200 W` (`nvidia-smi -pl 200`) no boot e reaplica após o retorno de suspensão/hibernação. Para verificar ou sobrescrever localmente:
  ```bash
  nvidia-smi -q -d POWER | grep -E "Power Limit|Default Power Limit"
  sudo systemctl edit nvidia-power-limit.service
  ```
- **Perfil de energia no KDE:** no uso diário, prefira o perfil **Equilibrado (`balanced`)** em vez de *Desempenho* (`throughput-performance`), evitando `dirty_bytes` elevados em cache Btrfs e `min_perf_pct` constantes.

### 8.3 Troubleshooting por sintoma

| Sintoma | Verificação |
| :--- | :--- |
| GPU NVIDIA invisível (`nvidia-smi` vazio) | Secure Boot/MOK (§1.1): `mokutil --sb-state`, `journalctl -u nvidia-cdi-refresh` |
| Desbloqueio TPM não acontece | Re-execute `sudo kinoite-setup-tpm --pin` (§2.2) após atualizar firmware/MOK; o token é confirmado no header LUKS2 |
| `--device amd.com/gpu=all` / `nvidia.com/gpu=all` not found | CDI gerado? `ls /run/cdi` (AMD: imagem; NVIDIA: `nvidia-cdi-refresh`) |
| Update de SO não aplicou | Fica **staged**: reinicie (`pending-updates` para conferir) |
| AppImage aborta com "AppImages require FUSE to run" | A imagem já traz FUSE2 (`rpm -q fuse fuse-libs`, `ldconfig -p \| grep libfuse.so.2`, `ls -l /usr/bin/fusermount` deve estar `-rwsr-xr-x`); se o binário ainda reclamar, rode com `./app.AppImage --appimage-extract-and-run` |
| Remote Rclone não monta | Token expirado: reconecte o remote (§5) |

## 9. Ruído Conhecido de Log (Upstream)

Mensagens benignas que podem aparecer no `journalctl` e não indicam regressão do projeto:

- **`systemd-remount-fs.service`** — `overlay: No changes allowed in reconfigure` no composefs. O root é `ro` por design e rejeita remount; o drop-in `60-composefs.conf` (`ConditionPathIsReadWrite=/`) evita a falha. Referências: [Bugzilla 2348934](https://bugzilla.redhat.com/show_bug.cgi?id=2348934) e [bootc #971](https://github.com/bootc-dev/bootc/issues/971).
- **`grub-boot-success.service`** — unit de usuário do `grub2-tools` que tenta gravar `boot_success` em `/boot/grub2/grubenv`, inviável com `/boot` `ro` no bootc. O timer é mascarado por `common-systemd.yml`; o rollback é responsabilidade do bootc/bootupd. Referência: [Silverblue #625](https://github.com/fedora-silverblue/issue-tracker/issues/625).
- **`systemd-tmpfiles`** — `"/home" already exists and is not a directory` e `fchmod() of / failed: Read-only file system`: `/home` é symlink para `/var/home` e `/` é `ro` no composefs.
- **udev no initramfs** — `Failed to resolve group 'lp'/'disk'/'kvm'`: o initramfs do dracut usa um `/etc/group` mínimo; as regras ignoram os grupos ausentes.
- **`smartd`** — `Device: /dev/sda [SAT], no ATA CHECK POWER STATUS support`: o HDD não suporta o comando; o `-n standby` é ignorado e o smartd segue ativo.
- **IBus** — `Two services allocated for the same bus name org.freedesktop.IBus`: conflito de ativação D-Bus entre serviços de sessão; inofensivo.
- **`tailscaled`** — `PollNetMap: unexpected EOF` e `logtail: ... 429`: reconexão/limite transitório do control plane.
- **Brave/Chromium** — `'--ozone-platform=wayland' is not compatible with Vulkan`: caso configure flags Wayland manualmente, o navegador faz fallback; o aviso é inofensivo.
- **`KSplash`** — `dbus-:1.3-org.kde.KSplash@0.service: Failed with result 'exit-code'` uma vez por login (presente em todos os boots verificados); serviço transitório do splash screen do KDE — a sessão abre normalmente logo em seguida, sem relação com o projeto.
