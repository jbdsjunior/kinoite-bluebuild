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

# Show compact system summary once per graphical session, not once per tab:
# FASTFETCH_SHOWN alone only lives in one shell process, and every new Konsole
# tab is a fresh top-level shell. The marker in $XDG_RUNTIME_DIR (tmpfs,
# cleared at logout) is what actually delimits the session; when the runtime
# dir is unavailable the marker cannot be created and FASTFETCH_SHOWN keeps
# the old per-shell behaviour as fallback. (skip embedded IDE terminals)
case "${TERM_PROGRAM:-}" in
    vscode|cursor|zed) ;;
    *)
        _ff_marker="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/kinoite-fastfetch-shown"
        if [ -t 1 ] && [ -z "${FASTFETCH_SHOWN:-}" ] && [ ! -e "$_ff_marker" ] && command -v fastfetch >/dev/null 2>&1; then
            export FASTFETCH_SHOWN=1
            : >>"$_ff_marker" 2>/dev/null || true
            if [ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc" ] && [ -f "/usr/share/fastfetch/config.jsonc" ]; then
                fastfetch --config /usr/share/fastfetch/config.jsonc
            else
                fastfetch
            fi
        fi
        unset _ff_marker
        ;;
esac
