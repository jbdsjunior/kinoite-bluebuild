#!/bin/sh

# Critical flow: bypass non-interactive shell sessions
case "$-" in
    *i*) ;;
      *) return 0 2>/dev/null || exit 0 ;;
esac

alias ls='ls --color=auto'
alias ll='ls -lh --color=auto --group-directories-first'
alias la='ls -lha --color=auto --group-directories-first'
alias grep='grep --color=auto'

# Security alert: prevent accidental file truncation or overwriting
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'

alias reload-profile='exec "${SHELL:-/bin/bash}" -l'

# Always enforce image Topgrade defaults from /usr/share/topgrade/ over local ~/.config/topgrade.toml
_kinoite_topgrade() {
    _kinoite_remaining=$#
    while [ "$_kinoite_remaining" -gt 0 ]; do
        _kinoite_remaining=$((_kinoite_remaining - 1))
        case "$1" in
            --config)
                shift
                if [ "$_kinoite_remaining" -gt 0 ]; then
                    _kinoite_remaining=$((_kinoite_remaining - 1))
                    shift
                fi
                continue
                ;;
            --config=*) ;;
            *) set -- "$@" "$1" ;;
        esac
        shift
    done
    unset _kinoite_remaining
    if [ -f "/usr/share/topgrade/topgrade.toml" ]; then
        command topgrade --config /usr/share/topgrade/topgrade.toml "$@"
    else
        command topgrade "$@"
    fi
}

alias topgrade='_kinoite_topgrade'
alias update='_kinoite_topgrade -cy --no-ask-retry --auto-retry 2 --only system flatpak'
alias update-all='_kinoite_topgrade -cy --no-ask-retry --auto-retry 2'
alias sysup='sudo bootc upgrade'

# Critical flow: disaster recovery and deployment rollback
alias rollback='sudo bootc rollback'
alias kargs='rpm-ostree kargs'
alias kargs-edit='sudo rpm-ostree kargs --editor'
alias check-kargs='kinoite-check-kargs'
alias config-diff='sudo ostree admin config-diff'
alias status-ostree='rpm-ostree status'
alias status-bootc='sudo bootc status'
alias pending-updates='sudo bootc status'

alias status-fw='systemctl status firewalld'
alias status-dns='systemctl status systemd-resolved'
alias status-tailscale='tailscale status'
alias status-flatpak-system='systemctl status flatpak-system-update.timer'
alias status-flatpak-user='systemctl --user status flatpak-user-update.timer'
alias status-bootc-update='systemctl status bootc-fetch-apply-updates.timer'
alias status-rclone='systemctl --user list-units "rclone@*.service"'
alias logs-rclone='journalctl --user -u "rclone@*" -f'
alias restart-rclone='systemctl --user restart "rclone@*"'

alias podman-cleanup='podman system prune -af && podman volume prune -f'
alias distrobox-list='distrobox list'
alias podman-ps='podman ps -a'

# System setup and GPU telemetry
alias setup-tpm='sudo kinoite-setup-tpm'
# nvidia-smi only exists on the CUDA flavor; guard so AMD shells stay clean.
if command -v nvidia-smi >/dev/null 2>&1; then
    alias gpu-status='nvidia-smi'
    alias gpu-watch='watch -n 1 nvidia-smi'
fi
