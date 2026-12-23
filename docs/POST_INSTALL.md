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

## 4. Montagens FUSE de nuvem (Rclone)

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

## 5. Rollback e recuperação

```bash
# Reverter para o deployment anterior
sudo bootc rollback
systemctl reboot

# Reverter para o Fedora Kinoite upstream oficial
sudo bootc switch quay.io/fedora/fedora-kinoite:latest

# Logs da atualização automática em background
journalctl -u bootc-fetch-apply-updates.service -n 50 --no-pager
```

## 6. Senha do GRUB e do root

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

## 7. Comportamentos padrão da imagem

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

### 7.1 Detecção de GPUs

A imagem não depende de endereços PCI estáticos: permissões DRM são resolvidas pelo driver (`amdgpu`), e o CDI AMD assume a AMD como primeira GPU (invariante do perfil headless, no qual `nvidia-drm` está bloqueado):

| Elemento | Mecanismo | Arquivo |
| :--- | :--- | :--- |
| Permissões DRM | Upstream (`50-udev-default.rules`: `renderD*` 0666); `70-hardware.rules` concede `uaccess` apenas a periféricos USB/Android | [`files/base/usr/lib/udev/rules.d/70-hardware.rules`](../files/base/usr/lib/udev/rules.d/70-hardware.rules) |
| CDI AMD (ROCm/HIP) | Estático por desenho do perfil: `/dev/dri/renderD128`, `/dev/dri/card0` e `/dev/kfd` (CDI não aceita symlink `hostPath`) | [`files/rocm/etc/cdi/amdgpu.yaml`](../files/rocm/etc/cdi/amdgpu.yaml) |
