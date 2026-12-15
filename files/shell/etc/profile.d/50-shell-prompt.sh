#!/bin/sh

# Critical flow: bypass non-interactive shell sessions immediately
case "$-" in
    *i*) ;;
      *) return 0 2>/dev/null || exit 0 ;;
esac

if command -v starship >/dev/null 2>&1; then
    if [ -z "${STARSHIP_CONFIG:-}" ] && [ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml" ] && [ -f "/usr/share/starship/starship.toml" ]; then
        export STARSHIP_CONFIG="/usr/share/starship/starship.toml"
    fi

    if [ -n "${BASH_VERSION:-}" ]; then
        eval "$(starship init bash)"
    elif [ -n "${ZSH_VERSION:-}" ]; then
        eval "$(starship init zsh)"
    fi
fi

# Show compact system summary once per interactive terminal/tab (skip nested
# subshells via FASTFETCH_SHOWN and embedded IDE terminals).
case "${TERM_PROGRAM:-}" in
    vscode|cursor|zed) ;;
    *)
        if [ -t 1 ] && [ -z "${FASTFETCH_SHOWN:-}" ] && command -v fastfetch >/dev/null 2>&1; then
            export FASTFETCH_SHOWN=1
            if [ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc" ] && [ -f "/usr/share/fastfetch/config.jsonc" ]; then
                fastfetch --config /usr/share/fastfetch/config.jsonc
            else
                fastfetch
            fi
        fi
        ;;
esac
