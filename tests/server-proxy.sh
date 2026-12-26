#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home"
dir="$HOME/.local/share/terminal-setup/proxy"
launcher="$HOME/.local/bin/terminal-proxy"
mkdir -p "$HOME/.pixi/bin" "$scratch/bin"
ln -s "$(command -v zsh)" "$HOME/.pixi/bin/zsh"
# Install the Linux startup files, including the managed Bash SSH bridge.
data='{"chezmoi":{"os":"linux","arch":"amd64"}}'
chezmoi -S "$root/starter" -D "$HOME" --override-data "$data" apply --exclude scripts --no-tty
chezmoi -S "$root/starter" --override-data "$data" execute-template \
    < "$root/starter/run_onchange_before_configure-bash-ssh.sh.tmpl" > "$scratch/install.sh"
bash "$scratch/install.sh"
# Keep the suite offline. The separate Python tests exercise actual /proc parsing.
cat > "$scratch/bin/uv" <<'UV'
#!/bin/bash
[[ "$1" == venv ]] || exit 0
mkdir -p "${!#}/bin"
cat > "${!#}/bin/python" <<'STUB'
#!/bin/sh
echo probe >> "$HOME/calls"
cat "$HOME/result"
STUB
chmod +x "${!#}/bin/python"
UV
chmod +x "$scratch/bin/uv"
setup() {
    PATH="$scratch/bin:$PATH" TERMINAL_SETUP_TEST_PLATFORM=debian "$root/server-setup.sh" --proxy "$@" >/dev/null
}
clean() {
    env -i HOME="$HOME" PATH="$HOME/.local/bin:$HOME/.pixi/bin:/usr/bin:/bin" "$@"
}
check() {
    if [[ "$1" != "$2" ]]; then
        printf 'FAIL: expected <%s>, got <%s>\n' "$1" "$2" >&2
        exit 1
    fi
}
blocked() {
    local rc=0
    "$@" 2> "$scratch/reason" || rc=$?
    check 125 "$rc"
    [[ ! -e "$scratch/ran" && -s "$scratch/reason" ]]
}
setup --auto --dry-run
[[ ! -e "$dir" && ! -e "$launcher" ]]
setup
echo ready:17891 > "$HOME/result"
check '' "$(clean zsh -c 'print -rn -- "$https_proxy"')"
check 'manual' "$(clean https_proxy=manual "$launcher" inherit -- sh -c 'printf %s "$https_proxy"')"
[[ ! -e "$HOME/calls" ]]
addr=http://127.0.0.1:17891
check "$addr" "$(clean "$launcher" required -- sh -c 'printf %s "$HTTPS_PROXY"')"
setup --auto
setup --auto
check "$addr" "$(clean bash -c '. ~/.bashrc; sh -s' <<'SH'
printf %s "$http_proxy"
SH
)"
check "$addr" "$(clean bash --rcfile "$HOME/.bashrc" -ic 'printf %s "$https_proxy"' 2>/dev/null)"
check "$addr|socks5h://127.0.0.1:17891" "$(clean zsh -c 'print -rn -- "$HTTP_PROXY|$all_proxy"')"
check 'local.test,internal.test,localhost,127.0.0.1,::1' "$(clean NO_PROXY=internal.test no_proxy=local.test "$launcher" auto -- sh -c 'printf %s "$no_proxy"')"
check 'manual|' "$(clean http_proxy=manual zsh -c 'print -rn -- "$http_proxy|$ALL_PROXY"')"
check 'direct' "$(clean HTTP_PROXY=manual "$launcher" off -- zsh -c 'print -rn -- "${HTTP_PROXY:-direct}"')"
check 'manual' "$(clean HTTPS_PROXY=manual "$launcher" inherit -- zsh -c 'print -rn -- "$HTTPS_PROXY"')"
check 'direct' "$(clean zsh -ic 'proxy_off >/dev/null; zsh -c "$1"' zsh 'print -rn -- "${https_proxy:-direct}"' < /dev/null)"
check "$addr" "$(clean zsh -ic 'proxy_off >/dev/null; proxy_on; print -rn -- "$https_proxy"' < /dev/null)"
# The child sees an updated port. A manually replaced value survives a shutdown.
check 'http://127.0.0.1:17892' "$(clean zsh -c 'echo ready:17892 > "$HOME/result"; zsh -c "$1"' zsh 'print -rn -- "$HTTPS_PROXY"')"
check 'manual||' "$(clean zsh -c 'export HTTPS_PROXY=manual; echo inactive > "$HOME/result"; zsh -c "$1"' zsh 'print -rn -- "$HTTPS_PROXY|$http_proxy|$ALL_PROXY"')"
check 'direct' "$(clean zsh -c 'print -rn -- "${https_proxy:-direct}"')"
for result in inactive port-conflict unverified timeout ready:65536 'ready:bad'; do
    echo "$result" > "$HOME/result"
    blocked clean "$launcher" required -- touch "$scratch/ran"
done
echo ready:17891 > "$HOME/result"
blocked clean no_proxy='*' "$launcher" required -- touch "$scratch/ran"
blocked clean HTTP_PROXY=manual "$launcher" required -- touch "$scratch/ran"
report="$(clean https_proxy=private-value HTTPS_PROXY=different "$launcher" status)"
[[ "$report" == *ready:17891* && "$report" == *unmanaged=yes* && "$report" != *private-value* ]]
[[ "$report" == *https_proxy=case-conflict* ]]
rc=0
printf 'payload\0bytes' > "$scratch/input"
clean "$launcher" required -- sh -c 'test "$1" = "a b" && cat; exit 37' sh 'a b' \
    < "$scratch/input" > "$scratch/output" || rc=$?
check 37 "$rc"
cmp "$scratch/input" "$scratch/output"
setup --disable
check '' "$(clean zsh -c 'print -rn -- "$https_proxy"')"
check "$addr" "$(clean "$launcher" auto -- sh -c 'printf %s "$https_proxy"')"

# A real client must reach our loopback HTTP proxy. No upstream network is used.
python3 - "$launcher" <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
import os
from pathlib import Path
import subprocess
import sys
import threading

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(self.path.encode())

    def log_message(self, *args):
        pass

with HTTPServer(("127.0.0.1", 0), Handler) as server:
    server.timeout = 5
    Path.home().joinpath("result").write_text(f"ready:{server.server_port}\n")
    worker = threading.Thread(target=server.handle_request, daemon=True)
    worker.start()
    target = "http://download.invalid/update"
    response = subprocess.check_output(
        [sys.argv[1], "required", "--", "curl", "-q", "-fsS", "--max-time", "3", target],
        env={"HOME": os.environ["HOME"], "PATH": "/usr/bin:/bin"}, text=True)
    assert response == target
    worker.join(timeout=5)
PY
echo 'Optional proxy launcher and SSH tests passed.'
