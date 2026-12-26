# Optional applications and tools

[Back to README](README_EN.md#optional-tools) · [中文](RECOMMENDATIONS.md)

The public starter installs only a reusable terminal and CLI baseline. This document consolidates optional applications, specialist CLIs, and Python tools; none are installed automatically. Select tools by machine role and add reviewed entries to private Brewfile, Pixi, or uv manifests when automatic restoration is needed.

- [macOS applications](#macos-apps)
- [Specialist CLI tools](#specialist-cli)
- [Optional uv tools](#uv-tools)

Accounts, tokens, provider settings, OAuth sessions, and application state belong in private configuration or application-owned storage. For server Codex environment and permission issues, see the [server configuration guide](CODEX_SERVER_EN.md).

<a id="macos-apps"></a>

## macOS applications

These applications are excluded from `starter/dot_Brewfile`. Run only the commands relevant to your machine.

### Terminals and workspaces

```sh
brew install --cask ghostty
brew tap manaflow-ai/cmux
brew install --cask cmux
```

### AI clients and configuration managers

```sh
brew install --cask codex
brew tap farion1231/ccswitch
brew install --cask cc-switch
brew tap stablyai/orca
brew install --cask orca
brew tap anomalyco/tap
if [ "$(uname -m)" = arm64 ]; then
  brew install --cask sbx
else
  echo "Skipping sbx: this Cask supports Apple Silicon only."
fi
```

### Desktop and device utilities

```sh
brew install --cask android-platform-tools
brew install --cask keka
brew install --cask monitorcontrol
brew install --cask spotify
brew install --cask switchhosts
```

<a id="specialist-cli"></a>

## Specialist CLI tools

On macOS, install the relevant Homebrew formulae:

```sh
brew install imagemagick
brew install poppler
brew install scrcpy
brew install wireguard-tools
```

On Linux/WSL or native Windows, first check whether conda-forge provides the package for the target platform, then add it to a private Pixi manifest or install it in a named global environment:

```sh
pixi search imagemagick
pixi search poppler
pixi global install --environment imagemagick imagemagick
pixi global install --environment poppler poppler
```

Pixi can only install packages published on conda-forge for the current platform. If `scrcpy`, `wireguard-tools`, or another specialist tool is unavailable, use its upstream installation method instead of adding it to the public baseline. Herdr is included in the macOS starter and is installed from `starter/dot_Brewfile`.

After installing a CLI, use the [completion guide](ZSH_COMPLETION_EN.md) to check whether its package already supplies Zsh completion before adding a startup command.

CodeBuddy is an optional AI-specific CLI. On macOS:

```sh
brew tap tencent-codebuddy/tap
brew install tencent-codebuddy/tap/codebuddy-code
```

Provider credentials, endpoints, OAuth sessions, and the CodeBuddy-specific PATH belong to private or application-owned configuration.

<a id="clashctl"></a>

### clashctl on a shared server

In one incident another instance owned proxy port `7890` and controller port `9090`. Moving our instance to `7891` and `9092` resolved the conflict. Later the service stopped, but a private `.zshenv` still directed new processes to `7891`. CodeBuddy reported `ECONNREFUSED`. These ports are specific to that incident.

- **User bus unavailable.** Run `systemctl --user is-active mihomo` in the affected terminal. If it still reports `Failed to connect to bus`, check the login session and the `bus` socket in the user's runtime directory. Changing proxy ports cannot restore the bus.
- **Address already in use.** Check listening addresses and UIDs with `ss -lntpe` and look for bind errors in `journalctl --user -u mihomo.service -n 60`. A service can appear active even after a bind failure. Choose unused ports for your instance and verify the proxy port and controller address in both `mixin.yaml` and `runtime.yaml`.
- **Connection refused.** Compare the listeners with `clashctl status`. Use `clashctl on` when you need the proxy. For direct access, remove stale defaults from private startup files and restart remote IDE services that inherited the old values.

With [automatic selection](SERVER_PROXY.md) enabled, `proxy_on` rechecks the listener owned by your account. Otherwise, in interactive Zsh, `proxy_on` requires an explicit `TERMINAL_PROXY_URL` when it detects `clashctl` to avoid falling back to `7890`. `proxy_off` clears uppercase and lowercase HTTP, HTTPS and ALL proxy variables in the current shell. It preserves bypass lists and leaves services running.

<a id="uv-tools"></a>

## Optional uv tools

The public uv manifest installs only `ruff`. Select other tools by project or machine role. Add a tool to a private `~/.myshell/uv-tools.toml` only when it should be restored on every machine using that private source.

### Harlequin

```sh
uv tool install harlequin
```

### Determined CLI compatibility environment

This preserves the interpreter and dependency combination for the specified older CLI, rather than prescribing these versions for every project:

```sh
uv tool install \
  --python 3.10 \
  --with PyYAML==5.3.1 \
  --with ruamel-yaml==0.17.40 \
  determined==0.19.10
```
