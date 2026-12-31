# Driver it87 out-of-tree — sensores IT8688E/IT8792E

As imagens `kinoite-amd` e `kinoite-nvidia` compilam o driver
`frankcrawford/it87` (commit `199d95835900468d05370419f747ba2769bf212e`) para o
kernel da imagem, assinam com a MOK estável do projeto e instalam em
`/usr/lib/modules/<kver>/updates/it87.ko.xz`. Certificado público em
`/usr/share/it87/mok.der`; fonte e licença em `/usr/src/it87/`.

## Enrollment MOK (uma vez por máquina)

```bash
sudo it87-mok-enroll
sudo systemctl reboot
```

No MOK Manager do firmware: Enroll MOK -> Continue -> Yes, digite a senha
temporária e escolha Reboot. Atualizações da imagem usam a mesma MOK; não há
novo enrollment nem nova senha MOK nos boots seguintes.

## Desbloqueio automático do disco (sem senha no boot)

Com a MOK final já inscrita, re-inscreva o TPM uma vez sem PIN:

```bash
sudo luks-tpm-setup /dev/nvme0n1p3 --no-pin
sudo systemctl reboot
```

O TPM2 sela a chave nos PCRs 7+14 (Secure Boot + shim/MOK). Se BIOS/firmware ou
a MOK mudarem, reexecute `luks-tpm-setup --no-pin` uma vez; mantenha a recovery
key offline.

## Verificação

```bash
modinfo -F signer it87
lsmod | grep it87
sensors
journalctl -b -u 'systemd-cryptsetup@*' --no-pager
```
