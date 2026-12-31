# Runbook de Instalação e Operação (`kinoite-amd` / `kinoite-nvidia`)

Transição para a imagem customizada, desbloqueio TPM 2.0, Rclone, rollback e senhas de boot.

## 1. Transição para a imagem customizada (`bootc`)

De uma instalação limpa do Fedora Kinoite upstream, em duas etapas:

1. **Bootstrap:** a instalação upstream não tem as chaves do repositório no GHCR nem a política de assinatura. O primeiro `switch` baixa a imagem e provisiona as chaves Cosign (`/etc/pki/containers/kinoite-*.pub`), a política (`/etc/containers/policy.json`) e os registros (`/etc/containers/registries.d/`), gerados na imagem pelo módulo `signing` do BlueBuild.
2. **Assinatura obrigatória:** após reiniciar na imagem customizada, `--enforce-container-sigpolicy` trava o deployment no modo assinado (`ostree-image-signed`), exigindo assinatura Cosign válida nas atualizações seguintes.

```bash
# Etapa 1: transição inicial no Fedora upstream
sudo bootc switch ghcr.io/jbdsjunior/kinoite-amd:latest       # estação AMD pura
sudo bootc switch ghcr.io/jbdsjunior/kinoite-nvidia:latest    # AMD display primária + NVIDIA CUDA/offload

systemctl reboot

# Etapa 2: assinatura obrigatória (após o boot na imagem customizada)
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-amd:latest
sudo bootc switch --enforce-container-sigpolicy ghcr.io/jbdsjunior/kinoite-nvidia:latest
```

Após a Etapa 2, reinicie e confirme com `sudo bootc status`. Não adie a Etapa 2: o timer de updates roda desde o primeiro boot (~1 min), embora a política embarcada já exija assinatura para este repositório.

Confira os kernel args com `rpm-ostree kargs`: no `kinoite-nvidia`, `/usr/lib/bootc/kargs.d/` mantém `nouveau` bloqueado e fixa `nvidia-drm.modeset=1` para a pilha NVIDIA (CUDA/offload), mantendo a AMD como display primária. Em ambos os flavors, `acpi_enforce_resources=lax` libera o SMBus PIIX4 usado pelo RGB off da RAM.

### 1.1 Chave MOK (`kinoite-nvidia` com Secure Boot)

Com UEFI Secure Boot ativo, `nvidia.ko`/`nvidia-uvm.ko` exigem o certificado MOK do build. Confira com `mokutil --sb-state`: o Secure Boot precisa estar habilitado no firmware — desligado, o enrollment é inútil e os módulos carregam sem assinatura. Sem o MOK inscrito, `nvidia.ko` e a geração do CDI (`nvidia-cdi-refresh`) falham; sintoma em `journalctl -u nvidia-cdi-refresh`.

1. Importe o certificado (só no primeiro setup) e defina uma senha temporária para autorizar o cadastro:
   ```bash
   sudo mokutil --import /etc/pki/akmods/certs/akmods-ublue.der
   ```
2. Reinicie (`systemctl reboot`); no MOK Manager (UEFI), selecione **Enroll MOK** -> **Continue** -> **Yes**, digite a senha e confirme com **Reboot**.
3. O certificado fica na NVRAM da placa-mãe e updates não pedem nova confirmação. Verificação: `nvidia-smi`.

### 1.2 MOK do driver it87 (sensores IT8688E — uma vez por máquina)

O driver out-of-tree do IT8688E é assinado com a MOK estável do projeto (`/usr/share/it87/mok.der`); a mesma chave vale para todas as atualizações da imagem.

```bash
sudo it87-mok-enroll
sudo systemctl reboot
# MOK Manager: Enroll MOK -> Continue -> Yes -> senha temporária -> Reboot
```

Verificação: `modinfo -F signer it87` (`kinoite-it87`) e `sensors`.

## 2. Instalação e desbloqueio TPM 2.0 (PCR 7 + 14)

### 2.1 Particionamento

No Anaconda, use o particionamento automático ou personalizado com **"Criptografar meus dados"** (LUKS2) ativado. Não crie swap em disco: o sistema provisiona ZRAM `zstd` de 50% da RAM (até 32 GB) via `60-zram.conf`.

### 2.2 Desbloqueio TPM 2.0 (fTPM + PIN opcional)

A partição LUKS raiz é detectada automaticamente:

```bash
sudo luks-tpm-setup          # interativo (pergunta sobre PIN)
sudo luks-tpm-setup --pin    # com PIN
sudo luks-tpm-setup --no-pin # só a chave fTPM, bound a PCR 7 + 14
```

Opcional: `sudo luks-tpm-setup /dev/nvme0n1p3 --pin` especifica o dispositivo; `--skip-recovery-key` pula a chave de recuperação offline (passo 2/4 padrão). Se a geração da chave de recuperação falhar, o script aborta sem inscrever o TPM; use `--skip-recovery-key` somente se aceitar o risco de perda de acesso em caso de mudança de firmware/TPM.

Com `--pin`, o disco só descriptografa após o PIN no boot; com `--no-pin`, o fTPM descriptografa sozinho em ~1s. Nos dois modos, PCR 7 + 14 verificam firmware e bootloader, impedindo acesso se o NVMe for removido fisicamente.

Para boot automático sem digitar senha, use `--no-pin` (TPM sem PIN; mantenha a recovery key offline). Após atualizar firmware UEFI ou inscrever novas chaves MOK, digite a senha uma vez e re-execute `luks-tpm-setup --no-pin`; o slot TPM é recriado de forma idempotente e o PCR 7+14 volta a casar. Com a MOK estável do projeto isso não se repete a cada atualização de imagem.

## 3. Montagens FUSE de nuvem (Rclone)

Os remotes montam em `/run/user/$UID/cloud/<Remote>`, com cache VFS em `~/.cache/rclone` (`0700`, NoCOW `+C`):

```bash
rclone config

systemctl --user enable --now rclone@GoogleDrive.service
systemctl --user enable --now rclone@OneDrive.service

# Token expirado:
rclone config reconnect GoogleDrive:
```

Os diretórios montados ficam em `/run/user/`, excluídos do indexador Baloo, e o `rclone@.service` bloqueia diretórios `.Trash-*` e `.Trash`.

## 4. Rollback e recuperação

O timer `bootc-fetch-apply-updates.timer` busca e **estagia** atualizações a cada hora sem reiniciar; o `bootc` aplica o deployment staged no próximo desligamento/boot. Para aplicar imediatamente, reinicie de forma planejada.

```bash
sudo bootc rollback && systemctl reboot
sudo bootc switch quay.io/fedora/fedora-kinoite:latest   # voltar ao upstream oficial
journalctl -u bootc-fetch-apply-updates.service -n 50 --no-pager
```

## 5. Senha do GRUB e do root

Para impedir edição da linha do kernel por quem tem acesso físico (`init=/bin/bash` etc.), defina as duas senhas.

`/boot` é montado `ro` no `fstab`; `grub2-setpassword` precisa dele gravável: monte temporariamente com `sudo mount -o remount,rw /boot` (e volte a `ro` ao terminar) ou defina a senha pelo firmware.

1. **GRUB:** `sudo grub2-setpassword` — o boot segue normal, mas editar parâmetros com `e` passa a exigir usuário `root` e a senha definida.
2. **Root:** `sudo passwd root` — no modo `emergency`/`rescue`, o shell de manutenção passa a exigir essa senha.

## 6. Diagnóstico de travamentos

- Kernel/journal do boot anterior: `journalctl -b -1 -k --no-pager`.
- Métricas históricas do sysstat: `sar -u -r -d -n DEV -f /var/log/sa/saDD` (substitua `DD` pelo dia).
- Erros de hardware (MCE/EDAC/RAS): `ras-mc-ctl --errors`.
- Histórico de sensores: `journalctl -u hwmon-snapshot.service`; alertas SMART/térmicos: `journalctl -u smartd.service`.
- Scrub Btrfs mensal: `systemctl list-timers btrfs-scrub-home.timer` e `journalctl -u btrfs-scrub-home.service`.
- Dumps após panic (root): `sudo cat /var/lib/systemd/pstore/*/00*/dmesg.txt` e `coredumpctl list`.
- Loop do CUPS com journal inflado e `cupsd` em 100% (permissões inseguras em `/usr/lib/cups/notifier`): `sudo systemctl mask --now cups.service cups.socket cups.path`; remova `/etc/cups/subscriptions.conf` antes de reativar após atualizar a imagem.

## 7. Backup e assinatura Git (recomendados)

A imagem é imutável e não define destino de backup. Configure backup externo do `/var/home` (ex.: `restic` ou `btrfs send/receive` para outro disco/máquina) e teste uma restauração. Para histórico verificável, assine commits/tags Git com chave SSH (`git config --global gpg.format ssh`, `commit.gpgsign true`, `tag.gpgsign true`).
