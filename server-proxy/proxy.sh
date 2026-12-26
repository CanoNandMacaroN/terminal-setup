# Shared by Bash, Zsh and the task launcher. Never evaluate probe output.
_terminal_proxy_probe() {
    local dir="$HOME/.local/share/terminal-setup/proxy" result
    result=$("$dir/venv/bin/python" -I "$dir/probe.py" </dev/null 2>/dev/null) || result=unverified
    case "$result" in
        ready:*)
            local port="${result#ready:}"
            case "$port" in
                ''|0*|*[!0-9]*|??????*) result=unverified ;;
                *) if [[ "$port" -gt 65535 ]]; then result=unverified; fi ;;
            esac ;;
        ''|*[!a-z0-9-]*) result=unverified ;;
    esac
    printf '%s\n' "$result"
}

_terminal_proxy_clear() {
    unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY
    unset TERMINAL_PROXY_MANAGED_PORT
}

# Leave manual edits intact even if another variable still has our old value.
_terminal_proxy_release() {
    local port="${TERMINAL_PROXY_MANAGED_PORT:-}" http socks
    unset TERMINAL_PROXY_MANAGED_PORT
    case "$port" in ''|*[!0-9]*) return 0 ;; esac
    http="http://127.0.0.1:$port"
    socks="socks5h://127.0.0.1:$port"
    if [[ ${http_proxy:-} == "$http" ]]; then unset http_proxy; fi
    if [[ ${HTTP_PROXY:-} == "$http" ]]; then unset HTTP_PROXY; fi
    if [[ ${https_proxy:-} == "$http" ]]; then unset https_proxy; fi
    if [[ ${HTTPS_PROXY:-} == "$http" ]]; then unset HTTPS_PROXY; fi
    if [[ ${all_proxy:-} == "$socks" ]]; then unset all_proxy; fi
    if [[ ${ALL_PROXY:-} == "$socks" ]]; then unset ALL_PROXY; fi
}

_terminal_proxy_external() {
    [[ -n "${http_proxy:-}${HTTP_PROXY:-}${https_proxy:-}${HTTPS_PROXY:-}${all_proxy:-}${ALL_PROXY:-}" ]]
}

# Keep both bypass lists, including private hostnames, out of subprocess arguments.
_terminal_proxy_bypass() {
    local rest="${no_proxy:-},${NO_PROXY:-},localhost,127.0.0.1,::1," entry merged=''
    while [[ -n "$rest" ]]; do
        entry=${rest%%,*}
        rest=${rest#*,}
        [[ -n "$entry" ]] || continue
        if [[ "$1" == required ]]; then
            case "$entry" in
                localhost|127.0.0.1|::1|'[::1]') ;;
                *) printf '%s\n' 'terminal-proxy: non-loopback bypass rule in no_proxy/NO_PROXY' >&2; return 1 ;;
            esac
        fi
        case ",$merged," in
            *",$entry,"*) ;;
            *) merged="${merged:+$merged,}$entry" ;;
        esac
    done
    export no_proxy="$merged" NO_PROXY="$merged"
}

_terminal_proxy_apply() {
    local mode="$1" result
    case "$mode" in
        inherit) return 0 ;;
        off)
            _terminal_proxy_clear
            export TERMINAL_PROXY_DISABLED=1
            return 0 ;;
        auto|required) ;;
        *) return 2 ;;
    esac
    _terminal_proxy_release
    if _terminal_proxy_external; then
        [[ "$mode" == auto ]] && return 0
        printf '%s\n' 'terminal-proxy: unmanaged proxy variables present' >&2
        return 1
    fi
    result=$(_terminal_proxy_probe)
    if [[ "$result" != ready:* ]]; then
        [[ "$mode" == auto ]] && return 0
        printf 'terminal-proxy: %s\n' "$result" >&2
        return 1
    fi
    _terminal_proxy_bypass "$mode" || return 1
    export TERMINAL_PROXY_MANAGED_PORT="${result#ready:}"
    export http_proxy="http://127.0.0.1:$TERMINAL_PROXY_MANAGED_PORT"
    export https_proxy="$http_proxy" HTTP_PROXY="$http_proxy" HTTPS_PROXY="$http_proxy"
    export all_proxy="socks5h://127.0.0.1:$TERMINAL_PROXY_MANAGED_PORT"
    export ALL_PROXY="$all_proxy"
}
