#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Keep the path short enough for a Unix socket on macOS too.
scratch="$(mktemp -d /tmp/terminal-session.XXXXXX)"
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home"
mkdir -p "$HOME/.pixi/bin"
ln -s "$(command -v zsh)" "$HOME/.pixi/bin/zsh"
data='{"chezmoi":{"os":"linux","arch":"amd64"}}'
chezmoi -S "$ROOT/starter" -D "$HOME" --override-data "$data" apply --exclude scripts --no-tty
chezmoi -S "$ROOT/starter" --override-data "$data" execute-template \
    < "$ROOT/starter/run_onchange_before_configure-bash-ssh.sh.tmpl" > "$scratch/install.sh"
bash "$scratch/install.sh"

# Redirect only the fixture's standard runtime path. Never touch the host bus.
runtime="$scratch/run/user/$EUID"
mkdir -p "$runtime" "$scratch/empty"
helper="$HOME/.myshell/functions/user-bus.sh"
sed "s|/run/user/|$scratch/run/user/|g" "$helper" > "$scratch/helper"
mv "$scratch/helper" "$helper"
clean_env() {
    env -i HOME="$HOME" PATH="$HOME/.pixi/bin:/usr/bin:/bin" "$@"
}
# A child process must receive the exports, just like systemctl --user.
echo 'printf "%s|%s" "$XDG_RUNTIME_DIR" "$DBUS_SESSION_BUS_ADDRESS"' > "$HOME/probe"
probe='sh "$HOME/probe"'
check() {
    if [[ "$1" != "$2" ]]; then
        printf 'FAIL: expected <%s>, got <%s>\n' "$1" "$2" >&2
        exit 1
    fi
}
check '|' "$(clean_env zsh -c "$probe")"
touch "$runtime/bus"
check '|' "$(clean_env zsh -c "$probe")"
rm "$runtime/bus"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$runtime/bus"
expected="$runtime|unix:path=$runtime/bus"
check "$expected" "$(clean_env zsh -c "$probe")"
check "$expected" "$(clean_env bash -c ". ~/.bashrc; $probe")"
check "$expected" "$(clean_env bash --rcfile "$HOME/.bashrc" -ic "$probe" 2>/dev/null)"
check "$expected" "$(clean_env XDG_RUNTIME_DIR="$runtime" zsh -c "$probe")"
check "$scratch/empty|" "$(clean_env XDG_RUNTIME_DIR="$scratch/empty" zsh -c "$probe")"
check "$runtime|custom" "$(clean_env DBUS_SESSION_BUS_ADDRESS=custom zsh -c "$probe")"

# Exercise the starter's real Zsh autoload path, without starting a service.
clean_env zsh -ic '
    set -e
    [[ -z $http_proxy$HTTP_PROXY$https_proxy$HTTPS_PROXY$all_proxy$ALL_PROXY ]]
    if ! command -v clashctl >/dev/null; then
        proxy_on >/dev/null
        [[ $http_proxy == http://127.0.0.1:7890 ]]
        proxy_off >/dev/null
    fi
    clashctl() { exit 9; }
    export http_proxy=http://127.0.0.1:17891 all_proxy=socks5h://127.0.0.1:17891
    export ALL_PROXY=$all_proxy NO_PROXY=localhost
    if proxy_on > /dev/null 2>&1; then echo "proxy_on ignored clashctl" >&2; exit 1; fi
    [[ $http_proxy == http://127.0.0.1:17891 && -z $HTTPS_PROXY ]]
    unfunction clashctl
    mkdir "$HOME/.clashctl"
    if proxy_on > /dev/null 2>&1; then echo "proxy_on ignored ~/.clashctl" >&2; exit 1; fi
    export TERMINAL_PROXY_URL=http://127.0.0.1:17892
    proxy_on >/dev/null
    [[ $http_proxy == $TERMINAL_PROXY_URL && $HTTPS_PROXY == $TERMINAL_PROXY_URL ]]
    proxy_off >/dev/null
    [[ -z $http_proxy$HTTP_PROXY$https_proxy$HTTPS_PROXY$all_proxy$ALL_PROXY && $NO_PROXY == localhost ]]
' < /dev/null
for platform in darwin windows; do
    managed="$(chezmoi -S "$ROOT/starter" --override-data "{\"chezmoi\":{\"os\":\"$platform\"}}" managed --include files)"
    [[ "$managed" != *user-bus.sh* ]]
done
echo 'Linux user session tests passed.'
