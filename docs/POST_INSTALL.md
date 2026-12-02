# Runbook de Instalação e Operação (`kinoite-amd` / `kinoite-cuda`)

Guia operacional para particionamento LUKS2/Btrfs, desbloqueio seguro TPM 2.0, manutenção e montagens Rclone.

---

## 1. Instalação e Desbloqueio TPM 2.0 (PCR 7 + 14)

### 1.1 Particionamento Recomendado

No instalador do Fedora (Anaconda), selecione o particionamento automático ou personalizado com a opção **"Criptografar meus dados"** (LUKS2) ativada.
Não crie partição de swap em disco; o sistema provisiona automaticamente **32 GB de ZRAM `zstd`** via `60-zram.conf` (`vm.swappiness=150`).

### 1.2 Configurar Desbloqueio Seguro TPM 2.0 (Dois Fatores: Hardware fTPM + PIN)

Execute o utilitário integrado de provisionamento (a partição LUKS raiz é detectada automaticamente):

```bash
# Provisionamento interativo (pergunta se deseja cadastrar PIN de segurança):
sudo kinoite-setup-tpm

# Ou defina explicitamente com PIN (Recomendado - 2 Fatores: Hardware fTPM + PIN):
sudo kinoite-setup-tpm --pin

# Modo desatendido sem PIN (apenas chave de hardware fTPM bound a PCR 7 + 14):
sudo kinoite-setup-tpm --no-pin
```

*(Opcional: caso queira especificar explicitamente um dispositivo, utilize `sudo kinoite-setup-tpm /dev/nvme0n1p3 --pin`)*.

> [!TIP]
> **Proteção Física de Dois Fatores (PIN + PCR 7/14):** Com a opção `--pin`, o disco só é descriptografado pelo TPM se o usuário digitar o PIN no teclado durante a inicialização. Com `--no-pin`, o fTPM descriptografa o disco automaticamente em ~1s mantendo a tela de login padrão do usuário. Em ambos os modos, a integridade do firmware e bootloader é verificada via PCR 7 + 14, impedindo acesso a dados se o NVMe for fisicamente removido.

> [!NOTE]
> **Pós-Atualização de Firmware (UEFI) ou Chave MOK:** Se atualizar o firmware da placa-mãe ou inscrever novas chaves MOK, digite a senha manual no primeiro boot e re-execute o comando (`sudo kinoite-setup-tpm --pin` ou `--no-pin`), que recria o slot TPM de forma idempotente.

---

## 2. Transição para a Imagem Customizada (`bootc`)

A transição a partir de uma instalação limpa do Fedora Kinoite upstream segue um protocolo de **duas etapas**:

1. **Bootstrap inicial (sem imposição de política prévia):** A instalação limpa do Fedora Kinoite upstream ainda não possui as chaves públicas do seu repositório no GHCR nem a política de verificação configurada. O primeiro switch baixa a imagem OCI customizada e provisiona as chaves públicas Cosign (`/etc/pki/containers/kinoite-*.pub`), a política de contêineres (`/etc/containers/policy.json`) e os registros (`/etc/containers/registries.d/`).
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

### 2.1 Inscrição e Permanência da Chave MOK (`kinoite-cuda` com Secure Boot)

Ao utilizar a imagem CUDA (`kinoite-cuda`) em placas-mãe com **UEFI Secure Boot ativo**, os módulos do driver proprietário NVIDIA (`nvidia.ko`, `nvidia-uvm.ko`) exigem a inscrição do certificado Machine Owner Key (MOK) do build:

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

## 3. Manutenção e Auditoria do Sistema (`kinoite-optimize`)

O utilitário integrado (também disponível via alias `sys-optimize`) opera em dois modos distintos:

| Modo | Comando | Comportamento |
| :--- | :--- | :--- |
| **Manutenção completa** | `sudo kinoite-optimize` | Executa as 6 fases: tmpfiles/NoCOW, saúde e reclaim do Btrfs, desfragmentação e compactação `.qcow2` de discos de VM, retenção do journald/thumbnails, higiene de contêineres Podman e a auditoria final. |
| **Auditoria somente leitura** | `sudo kinoite-optimize --audit` | Executa exclusivamente a auditoria dos 6 pilares, sem alterar o sistema. |
| **Higiene do `/etc`** | `sudo kinoite-etc-clean` | Classifica cada entrada do `/etc` (ruído regenerável, identidade do host, segredos e arquivos da imagem) sem alterar nada; `sudo kinoite-etc-clean --apply` remove apenas `noise`/`volatile` e regenera `ldconfig`/`update-ca-trust`. |
| **Ajuda** | `kinoite-optimize --help` | Lista modos e avisos de segurança. |

Os 6 pilares da auditoria canônica:

1. Supply Chain, chaves Cosign e assinatura criptográfica.
2. Resiliência de pacotes e ausência de downgrade (deriva upstream).
3. Armazenamento Btrfs NoCOW e gestão de memória/ZRAM.
4. Aceleração de GPU, Vulkan e Wayland zero-copy.
5. Resiliência de boot (GRUB limpo, SysRq REISUB, `sulogin`).
6. Governança de timers de manutenção e armazenamento.

Atalhos adicionais no terminal (`60-shell-aliases.sh`):
- `sysup`: `sudo bootc upgrade`.
- `rollback`: `sudo bootc rollback`.
- `config-diff`: `sudo ostree admin config-diff` (lista o que o host alterou em `/etc`).
- `etc-clean`: `sudo kinoite-etc-clean` (triagem e limpeza do `/etc`).
- `status-rclone` / `logs-rclone`: monitoramento de serviços Rclone do usuário.
- `setup-tpm`: `sudo kinoite-setup-tpm`.

### 3.1 Higiene do `/etc` (`kinoite-etc-clean`)

O `/etc` de um host bootc acumula estado que não pertence à imagem declarativa. O `kinoite-etc-clean` classifica cada entrada e nunca remove o que não seja comprovadamente descartável:

| Categoria | Exemplos | Ação |
| :--- | :--- | :--- |
| `noise` | `passwd-`, `group-`, `*.old`, `cups/subscriptions.conf.O`, `foomatic/hashes.d/*`, `plasma-setup-done`, `.updated` | Removido em `--apply`. |
| `volatile` | `ld.so.cache`, `adjtime`, `tuned/{active_profile,bootcmdline,profile_mode}`, `pki/ca-trust/extracted/*`, `selinux/targeted/active/*` | Removido em `--apply`; `ldconfig` e `update-ca-trust extract` são executados em seguida. |
| `review` | `systemd/system.control/**` (escrito por `systemctl set-property`) | Apenas reportado; mover para `/usr/lib/systemd/system/*.d` ou remover manualmente. |
| `host` | `passwd`, `shadow`, `subuid`, `hostname`, `machine-id`, `nvme/hostnqn`, `nvme/hostid` | Nunca removido (identidade do host). |
| `secret` | `NetworkManager/system-connections/*.nmconnection`, `ssh/ssh_host_*` | Nunca removido; contém credenciais locais. |
| `managed` / `local` | `sudoers.d/*`, `pki/akmods/*`, `fstab`, `crypttab`, `kinoite/*`, `libvirt/*` | Nunca removido. |

Para auditar um log de `ostree admin config-diff` (inclusive de outra máquina) sem tocar no sistema:

```bash
sudo ostree admin config-diff | kinoite-etc-clean --diff -
# ou: kinoite-etc-clean --diff /caminho/config-diff.log
```

Use `--check` em automação para receber status `2` quando houver ruído descartável ou entradas em `review`. Os testes do utilitário usam `--root` para operar numa árvore isolada sem privilégios.

---

## 4. IA Local e Contêineres ROCm / CUDA (CDI)

A estação suporta aceleração na **RX 6600 XT** (variante `kinoite-amd` e base desktop da `kinoite-cuda`) e computação dedicada na **RTX 3080 Ti** (variante `kinoite-cuda`):

1. **Host (`llamafile`, `llama.cpp`, GGUF) via Vulkan 1.4 (`radv` na RX 6600 XT):**
   ```bash
   ./seu-modelo.llamafile --gpu vulkan -ngl 99
   ```
   *(SELinux já está configurado para execução local sem ajustes manuais)*.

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

- **Higiene:** Os diretórios remotos são montados em `/run/user/` (excluídos do indexador Baloo), o `rclone@.service` bloqueia diretórios `.Trash-*` e `.Trash` na montagem e o `kinoite-optimize` remove eventuais pastas `.Trash-*` residuais.

---

## 6. Rollback e Recuperação de Emergência

```bash
# Reverter para a imagem do deployment anterior
sudo bootc rollback
systemctl reboot

# Reverter para o Fedora Kinoite upstream oficial
sudo bootc switch quay.io/fedora/fedora-kinoite:latest

# Inspecionar logs de atualização automática em background
journalctl -u bootc-fetch-apply-updates.service -n 50 --no-pager
```

- **SysRq REISUB (`kernel.sysrq = 1`):** Em caso de congelamento gráfico, segure `Alt + SysRq` e digite pausadamente `R` → `E` → `I` → `S` → `U` → `B` para descarregar caches Btrfs e reiniciar com segurança.

---

## 7. Segurança de Bootloader e Console (Zero Unauthenticated Recovery)

Para garantir que terceiros com acesso físico não possam editar a linha do kernel (`init=/bin/bash` ou parâmetros não autorizados):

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
| DNS | `systemd-resolved` com Control D P2 (bloqueio de malware/ads) + `DNSOverTLS=opportunistic` (compatível com Tailscale MagicDNS), DNSSEC desativado de propósito | `/etc/systemd/resolved.conf.d/60-dns.conf` + `sudo systemctl restart systemd-resolved` |
| Firewall | Zona `tailscale` (target `ACCEPT`) para a interface `tailscale0` | `sudo firewall-cmd --permanent --delete-zone=tailscale` |
| Atualizações | `bootc update` e Flatpak (sistema e usuário) a cada 6 horas (`10m`–`15m` após boot/login, com jitter), aguardando rede online (`nm-online`) | `sudo systemctl edit bootc-fetch-apply-updates.timer` |
| `fstab` / `bootc` | `bootc-fstab-daemon-reload.service` executa `systemctl daemon-reload` após `bootc-fstab-edit.service` quando `/etc/fstab` é regravado no boot | `sudo systemctl disable --now bootc-fstab-daemon-reload.service` |
| KDE | Centralização de novas janelas (`Placement=Centered` + script `kinoite-window-center` em `kwinrc`) e Konsole translúcido (`Kinoite.profile`) | Preferências do sistema (configuração de usuário prevalece sobre `/etc/xdg`) |

### 8.1 Detecção Dinâmica de GPUs (Agnóstica a Slot PCI)

A imagem não depende mais de endereços PCI estáticos: os vínculos gráficos e de computação são resolvidos dinamicamente pelo driver do kernel (`amdgpu` / `nvidia`):

| Elemento | Mecanismo dinâmico | Arquivo |
| :--- | :--- | :--- |
| Symlink `primary-render` | Regra `udev` por `DRIVERS=="amdgpu"` | [`files/base/usr/lib/udev/rules.d/70-hardware.rules`](../files/base/usr/lib/udev/rules.d/70-hardware.rules) |
| CDI AMD (ROCm/HIP) | Mapeia `/dev/dri/renderD128`, `/dev/dri/card0` e `/dev/kfd` (CDI não aceita symlink `hostPath`) | [`files/rocm/etc/cdi/amdgpu.yaml`](../files/rocm/etc/cdi/amdgpu.yaml) |
| Auditoria (Pilar 4) | Varre `/sys/class/drm/renderD*/device/driver` para `amdgpu` e `nvidia` | [`files/base/usr/bin/kinoite-optimize`](../files/base/usr/bin/kinoite-optimize) |

Caso seja necessário forçar um nó específico durante uma auditoria manual, sobrescreva com `AMD_RENDER_PATH=... NVIDIA_RENDER_PATH=... kinoite-optimize --audit`.

### 8.2 Estabilidade UEFI/BIOS e Energia (AMD X570 + Ryzen 9 5950X + RTX 3080 Ti)

- **Checklist UEFI/BIOS recomendado (X570 + Zen 3 + Dual-GPU):**
  - `Power Supply Idle Control` = **`Typical Current Idle`** (*Advanced → AMD CBS → CPU Common Options*), evitando quedas de tensão em estados C6 de baixa corrente no Linux sem penalizar o *single-core boost*. Caso utilize PBO / Curve Optimizer, evite *offsets* negativos agressivos nos núcleos principais.
  - `Above 4G Decoding` = **`Enabled`** e `Re-Size BAR Support` = **`Auto`/`Enabled`**, garantindo abertura BAR1 completa de 16 GiB na RTX 3080 Ti (validado em `kinoite-optimize --audit`).
  - `Global C-state Control` = **`Enabled`**, `CPPC` = **`Enabled`** e `CPPC Preferred Cores` = **`Enabled`**, permitindo o escalonamento fino via `amd-pstate-epp`.
- **Consumo ocioso da RTX 3080 Ti (`P8 ~16 W`) e S3:** placas-mãe desktop X570 não expõem método ACPI `_PR3` para D3cold no slot PCIe nem S0ix; manter `NVreg_EnableS0ixPowerManagement=0` e `NVreg_DynamicPowerManagement=0x00` com `nvidia-persistenced` preserva estado `P8` estável (~16 W de piso, com picos internos de firmware até ~26 W a cada ~7 s e média ~20 W, comportamento esperado sem ação corretiva) sem riscos de travamento por D3/PME. Os parâmetros `NVreg_EnablePCIERelaxedOrderingMode=1` e `NVreg_EnableStreamMemOPs=1` otimizam DMA em bifurcação PCIe 4.0 x8 e kernels assíncronos CUDA, enquanto a preservação de VRAM no S3 ocorre nativamente no `nvidia-open` (`UseKernelSuspendNotifiers=1`) usando `/var/tmp/nvidia-pm` (`+C` NoCOW).
- **Otimização de Desempenho e Eficiência NVIDIA (`kinoite-nvidia-tune`):** o serviço `nvidia-tune.service` (e o hook pós-S3 `nvidia-tune-resume`) aplica no boot o perfil padrão **`efficiency`** (`200 W` de limite de potência, clocks destravados preservando o estado ocioso `P8 ~16 W` e Fan Stop `0%`, curva V/F `+100 MHz` no core e `+500 MHz` na memória em P0/P2 para compensar a redução do *CUDA Force P2 State*). Para testar outros perfis ou sobrescrever permanentemente:
  ```bash
  # Consultar telemetria, P-state, consumo e offsets atuais (ou alias gpu-status)
  kinoite-nvidia-tune status

  # Alternar perfil em runtime para benchmark (efficiency | balanced-safe | performance | stock)
  sudo kinoite-nvidia-tune apply --profile performance
  sudo kinoite-nvidia-tune reset

  # Customização persistente sem alterar a imagem (opcional)
  sudo mkdir -p /etc/kinoite
  printf 'NVIDIA_TUNE_PROFILE=balanced-safe\n' | sudo tee /etc/kinoite/nvidia-tune.conf
  sudo systemctl restart nvidia-tune.service
  ```
- **Perfil de energia no KDE:** no uso diário, prefira o perfil **Equilibrado (`balanced`)** em vez de *Desempenho* (`throughput-performance`), evitando `dirty_bytes=40%` em cache Btrfs e `min_perf_pct=100` constantes.
- **Auditoria automatizada (`kinoite-optimize --audit`):** verifica `pcie_port_pm=off`, isolamento headless (`nvidia-drm` bloqueado), parâmetros `nvidia` em `/proc/driver/nvidia/params`, abertura BAR1 (ReBAR) em hardware, PM PCI (`power/control=on`, `d3cold_allowed=0`), `nvidia-tune.service`, perfil TuneD/CPU (`amd-pstate-epp`), HDA (`snd_hda_intel` 0/N) e units de sistema falhadas (com allowlist para o `systemd-remount-fs` em root composefs). Em hosts antigos sem `pcie_port_pm=off`, adicione o karg de forma declarativa em `files/base/usr/lib/bootc/kargs.d/10-pcie-pm.toml` e aplique com um novo build/switch da imagem (evite edição manual via `rpm-ostree kargs`).

## 9. Ruído Conhecido de Log (Upstream)

Mensagens benignas que podem aparecer no `journalctl` e não indicam regressão do projeto:

- **`systemd-remount-fs.service`** — `overlay: No changes allowed in reconfigure` no composefs. O root é `ro` por design e rejeita remount; o drop-in `60-composefs.conf` (`ConditionPathIsReadWrite=/`) evita a falha. Referências: [Bugzilla 2348934](https://bugzilla.redhat.com/show_bug.cgi?id=2348934) e [bootc #971](https://github.com/bootc-dev/bootc/issues/971).
- **`grub-boot-success.service`** — unit de usuário do `grub2-tools` que tenta gravar `boot_success` em `/boot/grub2/grubenv`, inviável com `/boot` `ro` no bootc. O timer é mascarado por `common-systemd.yml`; o rollback é responsabilidade do bootc/bootupd. Referência: [Silverblue #625](https://github.com/fedora-silverblue/issue-tracker/issues/625).
- **`systemd-tmpfiles`** — `"/home" already exists and is not a directory` e `fchmod() of / failed: Read-only file system`: `/home` é symlink para `/var/home` e `/` é `ro` no composefs.
- **udev no initramfs** — `Failed to resolve group 'lp'/'disk'/'kvm'`: o initramfs do dracut usa um `/etc/group` mínimo; as regras ignoram os grupos ausentes.
- **`smartd`** — `Device: /dev/sda [SAT], no ATA CHECK POWER STATUS support`: o HDD não suporta o comando; o `-n standby` é ignorado e o smartd segue ativo.
- **IBus** — `Two services allocated for the same bus name org.freedesktop.IBus`: conflito de ativação D-Bus entre serviços de sessão; inofensivo.
- **`tailscaled`** — `PollNetMap: unexpected EOF` e `logtail: ... 429`: reconexão/limite transitório do control plane.
- **Brave/Chromium** — `'--ozone-platform=wayland' is not compatible with Vulkan`: o navegador faz fallback; o aviso é inofensivo.

Use `kinoite-optimize --audit` para detectar apenas desvios acionáveis do projeto.
