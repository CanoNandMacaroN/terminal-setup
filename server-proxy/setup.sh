#!/usr/bin/env bash
set -euo pipefail
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dir="$HOME/.local/share/terminal-setup/proxy"
bin="$HOME/.local/bin/terminal-proxy"
mode=task
dry=0
for arg in "$@"; do
    case "$arg" in
        --auto|--disable)
            [[ "$mode" == task ]] || { echo 'Choose only one startup option.' >&2; exit 2; }
            mode="${arg#--}" ;;
        --dry-run) dry=1 ;;
        *) echo 'Usage: ./server-setup.sh --proxy [--auto | --disable] [--dry-run]' >&2; exit 2 ;;
    esac
done
printf 'Optional proxy module: %s (%s)\n' "$dir" "$mode"
if (( dry )); then exit 0; fi
if [[ "$mode" == disable ]]; then
    if [[ -f "$dir/auto.sh" ]]; then rm -- "$dir/auto.sh"; fi
    echo 'Automatic selection disabled for new sessions. The task launcher is still installed.'
    exit 0
fi
if [[ -e "$bin" || -L "$bin" ]] && [[ "$(readlink "$bin" || :)" != "$dir/terminal-proxy" ]]; then
    echo "Refusing to replace an unrelated command: $bin" >&2
    exit 1
fi
umask 077
mkdir -p "$dir" "$HOME/.local/bin"
if [[ ! -x "$dir/venv/bin/python" ]]; then
    uv venv --python '>=3.9' "$dir/venv"
fi
uv pip install --python "$dir/venv/bin/python" --only-binary :all: 'PyYAML==6.0.3'
install -m 600 "$src/probe.py" "$src/proxy.sh" "$src/../starter/dot_myshell/functions/user-bus.sh" "$dir/"
install -m 700 "$src/terminal-proxy" "$dir/terminal-proxy"
if [[ ! -L "$bin" ]]; then ln -s "$dir/terminal-proxy" "$bin"; fi
if [[ "$mode" == auto || -f "$dir/auto.sh" ]]; then
    install -m 600 "$src/auto.sh" "$dir/auto.sh"
    echo 'Automatic selection enabled for shells with the terminal-setup startup hooks.'
    for target in "${ZDOTDIR:-$HOME}/.zshenv" "$HOME/.bashrc"; do
        if ! grep -Fq '.local/share/terminal-setup/proxy/auto.sh' "$target" 2>/dev/null; then
            printf 'Missing startup hook in %s. See SERVER_PROXY.md for private sources.\n' "$target" >&2
        fi
    done
fi
echo 'Check with ~/.local/bin/terminal-proxy status'
