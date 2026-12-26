# 可选应用与工具推荐

[返回 README](README.md#optional-tools) · [English](RECOMMENDATIONS_EN.md)

公共 starter 只安装通用终端与 CLI 基线。本文集中列出可选应用、专业 CLI 和 Python 工具，不会自动安装；根据机器用途选择，需要自动恢复时再加入私人 Brewfile、Pixi 或 uv 清单。

- [macOS 应用](#macos-apps)
- [专业 CLI](#specialist-cli)
- [可选 uv 工具](#uv-tools)

账号、Token、供应商配置、OAuth 会话和应用状态应由私人配置或应用自身管理，不进入公共 starter。服务器上的 Codex 环境与权限问题见 [服务器配置指南](CODEX_SERVER.md)。

<a id="macos-apps"></a>

## macOS 应用

这些应用不在 `starter/dot_Brewfile` 中。以下按用途分组，按需执行对应命令。

### 终端与工作区

```sh
brew install --cask ghostty
brew tap manaflow-ai/cmux
brew install --cask cmux
```

### AI 客户端与配置管理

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
  echo "跳过 sbx：此 Cask 仅支持 Apple Silicon。"
fi
```

### 桌面与设备工具

```sh
brew install --cask android-platform-tools
brew install --cask keka
brew install --cask monitorcontrol
brew install --cask spotify
brew install --cask switchhosts
```

<a id="specialist-cli"></a>

## 专业 CLI

macOS 可按需安装以下 Homebrew Formula：

```sh
brew install imagemagick
brew install poppler
brew install scrcpy
brew install wireguard-tools
```

Linux/WSL 或原生 Windows 上，先检查 conda-forge 是否提供当前平台的包，再加入私人 Pixi 清单，或安装到具名的 global 环境：

```sh
pixi search imagemagick
pixi search poppler
pixi global install --environment imagemagick imagemagick
pixi global install --environment poppler poppler
```

Pixi 只能安装 conda-forge 已收录且支持当前平台的包。`scrcpy`、`wireguard-tools` 等工具如果查不到，使用上游官方安装方式，不要加入公共基线。Herdr 已加入 macOS starter，可通过 `starter/dot_Brewfile` 安装。

添加 CLI 后，先用[补全教程](ZSH_COMPLETION.md)检查包是否已经提供 Zsh 补全，再决定是否需要额外的加载命令。

CodeBuddy 是可选 AI CLI，macOS 安装方式：

```sh
brew tap tencent-codebuddy/tap
brew install tencent-codebuddy/tap/codebuddy-code
```

CodeBuddy 的供应商凭据、服务地址、OAuth 会话和专用 PATH 属于私人或应用自身配置。

<a id="clashctl"></a>

### 共享服务器上的 clashctl

一次多用户端口冲突中，另一实例已占用代理端口 `7890` 和控制端口 `9090`。本实例改用 `7891` 和 `9092` 后恢复。后来服务停止，私人 `.zshenv` 仍给每个新进程设置 `7891`，CodeBuddy 因此报 `ECONNREFUSED`。这些端口仅用于说明这次排障。

- **无法连接用户总线**。在出错的终端检查 `systemctl --user is-active mihomo`。如果仍报 `Failed to connect to bus`，检查当前账号的登录会话和运行目录中的 `bus` 套接字。调整代理端口无法恢复用户总线。
- **端口被占用**。用 `ss -lntpe` 核对监听地址和 UID，再从 `journalctl --user -u mihomo.service -n 60` 检查绑定错误。服务显示 active 也可能绑定失败。为自己的实例选择空闲端口，同时核对 `mixin.yaml` 和 `runtime.yaml` 中的代理端口和控制地址。
- **连接被拒绝**。确认监听和 `clashctl status` 一致。需要代理时用 `clashctl on`。需要直连时，移除私人启动文件中失效的默认代理，重启仍继承旧变量的远程 IDE 服务。

启用[自动选择](SERVER_PROXY.md)后，`proxy_on` 会重新验证本账号的监听。未启用时，交互式 Zsh 的 `proxy_on` 检测到 `clashctl` 时要求显式提供 `TERMINAL_PROXY_URL`，避免退回到 `7890`。`proxy_off` 清除当前 Shell 中大小写两组 HTTP、HTTPS 和 ALL 代理变量，保留绕行列表，不停止服务。

<a id="uv-tools"></a>

## 可选 uv 工具

公共 uv 清单只安装 `ruff`。其他工具按项目或机器角色选择；确实需要在每台使用同一私人源的机器上恢复时，再加入私人 `~/.myshell/uv-tools.toml`。

### Harlequin

```sh
uv tool install harlequin
```

### Determined CLI 兼容环境

以下保留指定旧版 CLI 的解释器和依赖组合，并非要求所有项目使用这些版本：

```sh
uv tool install \
  --python 3.10 \
  --with PyYAML==5.3.1 \
  --with ruamel-yaml==0.17.40 \
  determined==0.19.10
```
