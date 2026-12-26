# Loaded only when installed explicitly with --proxy --auto.
. "$HOME/.local/share/terminal-setup/proxy/user-bus.sh"
. "$HOME/.local/share/terminal-setup/proxy/proxy.sh"

_terminal_proxy_on() {
    unset TERMINAL_PROXY_DISABLED
    export TERMINAL_PROXY_MODE=auto
    _terminal_proxy_apply auto
    if [[ -z "${TERMINAL_PROXY_MANAGED_PORT:-}" ]]; then
        printf '%s\n' 'No verified proxy selected. Run terminal-proxy status.' >&2
        return 1
    fi
}

# The Zsh starter autoloads its existing switches. Bash can use the same policy.
if [[ -n "${BASH_VERSION:-}" && $- == *i* ]]; then
    if ! command -v proxy_on >/dev/null 2>&1; then
        proxy_on() { _terminal_proxy_on; }
    fi
    if ! command -v proxy_off >/dev/null 2>&1; then
        proxy_off() { _terminal_proxy_apply off; }
    fi
fi

# Explicit task policies have already been applied by the launcher.
if [[ "${TERMINAL_PROXY_DISABLED:-}" != 1 && "${TERMINAL_PROXY_MODE:-auto}" == auto ]]; then
    _terminal_proxy_apply auto </dev/null 2>/dev/null
fi
