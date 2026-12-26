#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
zsh_bin="$(command -v zsh)"
home="$scratch/home"
prefix="$scratch/brew"
site="$prefix/share/zsh/site-functions"
extra="$prefix/opt/zsh-completions/share/zsh-completions"
pixi="$home/.pixi/completions/zsh"
mkdir -p "$home/bin" "$site" "$extra" "$pixi"

render() {
    HOME="$home" chezmoi -S "$root/starter" --override-data "{\"chezmoi\":{\"os\":\"$1\",\"arch\":\"$2\"}}" \
        execute-template < "$root/starter/dot_zshrc.tmpl" > "$home/.zshrc"
}
check() {
    env -i HOME="$home" PATH="$home/bin:/usr/bin:/bin" TERM=xterm-256color \
        HOMEBREW_PREFIX="${brew_prefix:-}" "$zsh_bin" -dfi -c '
        if [[ -n $HOMEBREW_PREFIX ]]; then
            fpath=("$HOMEBREW_PREFIX/share/zsh-completions" $fpath)
        fi
        . "$HOME/.zshrc"
        print -r -- "${_comps[herdr]}|${_comps[pnpm]}|${_comps[pn]}|${_comps[example]}|${_comps[extra]}"
        [[ -z $HOMEBREW_PREFIX || $fpath[(Ie)$HOMEBREW_PREFIX/share/zsh-completions] == 0 ]]
    ' < /dev/null > "$scratch/result"
    if [[ "$(cat "$scratch/result")" != "$1" ]]; then
        echo "Expected $1, got $(cat "$scratch/result")" >&2
        exit 1
    fi
}

# A non-login macOS shell may have brew but no site-functions in fpath.
cat > "$home/bin/brew" <<'SH'
#!/bin/sh
echo brew >> "$HOME/calls"
SH
for cli in herdr pnpm; do
    cat > "$home/bin/$cli" <<'SH'
#!/bin/sh
echo "${0##*/} $*" >> "$HOME/calls"
case "${0##*/}" in
    herdr) echo 'compdef _generated_herdr herdr' ;;
    pnpm) echo 'compdef _generated_pnpm pnpm pn' ;;
esac
SH
done
chmod +x "$home/bin/"*
ln -s pnpm "$home/bin/pn"
echo '#compdef herdr' > "$site/_herdr"
echo '#compdef pnpm' > "$site/_pnpm"
echo '#compdef extra' > "$extra/_extra"
brew_prefix="$prefix"
render darwin arm64
check '_herdr|_pnpm|_pnpm||_extra'
# A newly installed file must be discovered even with an existing dump.
[[ -s "$home/.zcompdump" ]]
echo '#compdef example' > "$site/_example"
render darwin amd64
check '_herdr|_pnpm|_pnpm|_example|_extra'
[[ ! -f "$home/calls" ]]

# No brew. Preserve Pixi's pn handler even if pnpm also registers pn.
unset brew_prefix
rm "$home/bin/brew"
echo '#compdef pn' > "$pixi/_custom_pn"
echo '#compdef example' > "$pixi/_pixi_example"
render linux amd64
check '_generated_herdr|_generated_pnpm|_custom_pn|_pixi_example|'
[[ "$(sort "$home/calls")" == $'herdr completion zsh\npnpm completion zsh' ]]
echo 'Zsh completion tests passed.'
