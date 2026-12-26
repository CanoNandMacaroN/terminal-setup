# terminal-setup Agent 同步指南

这份指南给负责配置、检查或维护终端环境的 Agent 使用。它把 Home、chezmoi 源状态和 `terminal-setup` 公共 starter 的边界固定下来，避免把缓存、凭据或个人应用误写入公共配置。

## 工作模型

项目有三个状态层：

- **Home 状态**：当前用户正在使用的 `~/.zshrc`、`~/.Brewfile` 和 `~/.myshell`。
- **chezmoi 源状态**：通常位于 `~/.local/share/chezmoi`，由 Git 管理，可能包含模板和加密文件。
- **terminal-setup starter**：本仓库的公共、无凭据基线，位于 `starter/`。

Home 与私人 chezmoi 源状态负责恢复个人环境。`terminal-setup` 只收录可复用的公共基线。个人应用、私有 tap、Cask、供应商配置、OAuth 会话、机器路径、Node 安装目录、pnpm store 和项目依赖都留在私人状态或应用自身状态中。

## 每次任务先做检查

首次部署时，跳过尚未安装或初始化的工具。Linux/WSL 上遇到克隆失败、Node 安装中断、登录后仍是 Bash，或只有远程下载很慢时，按[服务器安装与下载排障](#服务器安装与下载排障)处理。

```sh
git status --short --branch
./doctor.sh
chezmoi status --exclude scripts
chezmoi diff
```

再确认平台和架构：

```sh
uname -s
uname -m
chezmoi data
```

只读取与任务相关的目标。不要为了查看一个文件执行 `chezmoi apply`，也不要把解密后的敏感内容打印到聊天或日志。

## Home 同步到 chezmoi

用户明确要求同步当前环境时，按下面顺序操作：

1. 检查 `chezmoi status --exclude scripts`，记录所有修改、增加、删除和重命名。
2. 使用 `chezmoi source-path TARGET` 确认每个目标的源路径。
3. 对普通受管文件使用 `chezmoi re-add TARGET`。
4. 对 `.tmpl` 源文件手动保留模板分支，再把 Home 中确认过的行为合并到模板。`re-add` 不会替换模板逻辑。
5. 软件清单需要同步时才运行 `env-sync`。它只收回清单，不负责暂存、提交或推送。
6. 对每个目标重新运行 `chezmoi diff TARGET`，直到没有未解释的差异。

出现以下任一情况时暂停并报告：同一个目标的 Home 和源文件各自都有独立修改、源文件有未审查的删除或重命名、目标涉及加密迁移、或无法判断某一侧应该保留。不要用 `apply` 覆盖另一侧。

## chezmoi 源状态应用到 Home

先预览再应用：

```sh
chezmoi diff TARGET
chezmoi apply --dry-run --verbose --exclude scripts
chezmoi apply --exclude scripts
chezmoi verify --exclude scripts
```

软件清单或 `run_onchange` 脚本发生变化时，再单独检查脚本状态并执行完整的受控 apply。验证第二次 apply 不再产生变化。

## 发布规则

只有用户明确要求“同步并推送”时，Agent 才能提交和推送。发布前必须完成：

```sh
git diff --check
git status --short --branch
```

审查完整的修改、增加、删除和重命名列表。检查是否有明文密钥、Token、私有地址、个人应用状态或缓存。存在本项目提供的 `chezmoi-push` 时优先使用它的预览和发布流程。没有发布授权时只完成本地同步，不提交远端。

## terminal-setup 的公共边界

更新 `starter/` 时遵守这些约束：

- 使用 `.chezmoi.os`、`.chezmoi.arch` 和 `.chezmoi.homeDir` 处理平台、架构和 Home 路径差异。
- macOS 的 Homebrew 公式可以进入 `starter/dot_Brewfile`。个人 tap、Cask 和 GUI 应用进入推荐文档或私人 Brewfile。
- Linux/WSL 的 Pixi 清单只放跨机器的公共命令。Windows 使用现有 PowerShell 清单。
- Shell 独立初始化放在 `dot_zprofile.tmpl` 或 `dot_zshrc.tmpl`。不要把运行时缓存、包仓库和项目依赖加入 chezmoi。
- 中文 README、英文 README、推荐文档和测试需要保持行为同步。
- 修改安装器后运行完整测试，不要只做静态阅读。

当前基线使用下面的 Node 与 pnpm 所有权：

Node.js 25.0.0 起不再随发行版提供 Corepack。不要在安装器、模板或文档中恢复 `corepack enable`、`corepack prepare` 或把 Corepack 当作现成依赖。切换到新的 fnm Node 版本后，在该版本下重新执行 npm 全局安装 pnpm。

```text
fnm       → 安装和切换 Node
npm -g    → 为当前 fnm Node 安装 pnpm CLI
pnpm      → 项目依赖和 pnpm 全局命令
PNPM_HOME → pnpm 全局命令目录
```

安装器统一使用 npm 为当前 fnm Node 安装 pnpm。验证 Node、npm 和 pnpm 时，检查它们是否来自当前 fnm 版本，而不是 Codex 或其他工具注入的 fallback 路径。

## 服务器安装与下载排障

### 克隆报 `502 from proxy after CONNECT` 或下载超时

1. 在**实际失败的进程环境**中检查大小写两组 `http_proxy`、`https_proxy`、`all_proxy`、`no_proxy`，以及 Git 的 `http.proxy` 和按 URL 设置的代理。只报告变量是否存在、来源和测试结果。CONNECT 失败说明隧道未建立，单凭 502 不能断定仓库失效或沙箱拦截。
2. 用同一公开下载地址分别测当前环境和用户确认可用的代理。仅在网络策略允许时加 `--noproxy '*'` 测直连。回环地址指向下载进程所在的主机或容器，先确认代理在该环境中监听，保留有效的自定义代理。不要关闭 TLS 校验。

```sh
# 两个 URL 均不得包含凭据。代理地址由当前机器提供。
curl -sSL --max-time 15 -o /dev/null -w '%{http_code} %{speed_download}\n' "$TARGET_URL"
curl -sSL --max-time 15 --noproxy '' --proxy "${TERMINAL_PROXY_URL:?请先提供可信代理}" \
    -o /dev/null -w '%{http_code} %{speed_download}\n' "$TARGET_URL"
```

3. 确认代理有效后，在同一子 Shell 中导出变量并重试原命令。保留本机和内网的绕行规则，检查大小写是否冲突。不同 Agent 工具调用可能各自启动新 Shell。用原仓库的 `git ls-remote` 或实际下载验证，不能只测其他网站。

```sh
(
    : "${TERMINAL_PROXY_URL:?请先提供本机可信代理}"
    export http_proxy="$TERMINAL_PROXY_URL" https_proxy="$TERMINAL_PROXY_URL"
    export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$https_proxy"
    # 如需通用代理，按客户端支持的协议同步 all_proxy 和 ALL_PROXY
    git ls-remote "${REPO_URL:?请先指定仓库地址}" HEAD
)
```

### 无 sudo 或安装在 fnm 解压阶段中断

- 确认已有 Git 和 curl，先运行 `./server-setup.sh --user-only --dry-run`，再按授权运行 `./server-setup.sh --user-only`。此模式跳过 apt 和登录 Shell 变更。
- 若日志已显示 chezmoi 验证通过，随后 `fnm install --lts` 报 `failed to unpack .../npm/.npmrc`，检查安装器真实退出码、临时目录写权限、可用空间和沙箱文件拦截记录。管道末尾的 `tail` 可能掩盖失败。不要删除用户的 `~/.npmrc` 或清空整个下载缓存。
- 修复写入条件后，在获准写入的 Bash 环境中确认 Pixi 和 fnm 已在 PATH，按 [setup.sh](setup.sh) 的 `initialize_node` 顺序仅补跑失败阶段。若有残留，仅处理确认属于此次失败且不再使用的临时目录。

```bash
eval "$(fnm env --shell bash)"
fnm install --lts && fnm default lts-latest && fnm use lts-latest &&
    npm install --global pnpm@latest
```

在新登录会话核对 `command -v node npm pnpm` 和各自版本，再运行 `./doctor.sh`。Node 工具在 doctor 中属于可选项，需单独验收。

### 登录 Bash 没有转入 Zsh

即使 `chezmoi verify` 通过，也要单独检查 `~/.bashrc` 顶部的受管块。`apply --exclude scripts` 会跳过安装该块的钩子。若块已存在，按 `~/.bash_profile`、`~/.bash_login`、`~/.profile` 的顺序检查首个可读文件。确认没有间接加载或循环引用后，备份并在该文件中补上 Bash 专用的加载逻辑。

```sh
if [ -n "${BASH_VERSION:-}" ] && [ -r "$HOME/.bashrc" ]; then
    . "$HOME/.bashrc"
fi
```

按 [README 的中转验证步骤](README.md#应用验证和回退)检查 `bash -lic` 能进入 Zsh、命令和标准输入原样传递，普通 `bash -c` 仍执行 Bash。避免另加无条件的 `exec zsh`。

### 终端能下载，Agent 或 SSH 下载仍慢、反复重试

涉及共享服务器、clashctl、CodeBuddy 或 Antigravity Hub 时，先按[服务器代理方案](SERVER_PROXY.md)定位实际下载入口。先检查 `command -v terminal-proxy` 和 `terminal-proxy status`。模块按账号选装，旧版私人源可能缺少启动入口。

先确认谁启动下载。只在用户要求持久化时调整私人配置，受管文件先用 `chezmoi source-path` 定位源文件，再按目标预览、应用和验证。地址和凭据留在本机，启动脚本保持静默。

| 失败入口 | 检查和修复 |
| --- | --- |
| Zsh | 比较 `zsh -c` 和 `zsh -lic`。前者可读取 `~/.zshenv`，交互式函数由 `~/.zshrc` 加载。仅登录时出现偏差，检查系统和用户启动文件（含 `/etc/profile.d/`）是否覆盖变量。 |
| Agent 的非交互 Bash | 在实际工具调用中检查 `BASH_ENV`。优先配置启动器的环境或用户可控的加载入口。若 IDE 已指定运行时脚本（如 CodeBuddy），保留其初始化逻辑，避免直接改升级时会被替换的文件。单改 `~/.zshenv` 或 `~/.bashrc` 可能无效。 |
| SSH 执行 `sh -s`（如远程语言服务器安装） | 检查账号登录 Shell 和 `/bin/sh` 的实际指向。若外层 Bash 确实读取 `~/.bashrc`，在非交互 `return` 之前、受管块之外加载。内层 dash 依靠父进程导出的变量，优先从远程启动器或会话环境注入。 |

仅当目标机的 SSH 已启用 PAM，且实际 PAM 栈支持并启用了 `pam_env.so user_readenv=1`，才考虑备份后合并 `~/.pam_environment`。该选项已弃用，按本机 `pam_env.conf` 语法配置，勿写 Shell 命令或凭据。此改动会影响其他读取该文件的会话。`~/.ssh/environment` 也依赖服务端允许 `PermitUserEnvironment`。不要为此放宽系统策略。

**共享服务器上的 clashctl**。先区分用户总线不可用、端口冲突和旧代理变量，见[排障记录](RECOMMENDATIONS.md#clashctl)。Linux 的 `.zshenv` 和 Bash SSH 中转块加载 `user-bus.sh`，仅在当前用户拥有运行目录和总线套接字时补齐变量。不要把某台机器的代理端口写进公共启动脚本。

**跨 Shell 开关**。先在单次命令上验证 `terminal-proxy required -- COMMAND`。只有允许直连时才选择 `auto`。用户明确需要自动接入后，再运行 `./server-setup.sh --proxy --auto`。不要用启动脚本控制服务或擅自清空旧代理。先确认未标记变量的来源，排除大小写冲突。测试 `proxy_off`、子 Shell 保持关闭、`proxy_on` 和独立登录的行为。已有 IDE 进程需单独验证。

**用真实下载验收**。保存工作后重启仍持有旧环境的远程服务，建立新 SSH 会话。可从客户端用以下命令模拟安装入口，只输出变量名。

```sh
ssh "$SSH_HOST" 'sh -s' <<'SH'
env | awk -F= 'tolower($1) ~ /^(http|https|all|no)_proxy$/ {print $1}'
SH
```

在 Linux 上对自己的下载进程检查 `/proc/<PID>/environ`（按 NUL 分隔，仅取变量名），对照 `ss -tni` 的连接和两次采样的 `.partial.*` 文件大小，确认实际路径和进度。记录是否下载完成。保留可用旧版本和活动锁，回退时仅撤销本次配置并重连。

## Zsh 补全的跨平台维护

从已验证的私人配置提炼公共行为。同步时只带入各平台通用的初始化顺序、注册判断和测试，不复制个人路径、应用清单或生成的补全与缓存。按[补全教程](ZSH_COMPLETION.md)检查实际命令来源、`fpath` 和 `_comps`，运行 `bash tests/zsh-completion.sh` 覆盖有无 Homebrew、Pixi、自定义别名和新增文件。原生 Windows 使用独立的 PowerShell 配置。

## Herdr 配置

Herdr 是持久化终端工作区和 Agent 状态管理器。macOS starter 通过 Homebrew 安装它。先让 `compinit` 注册包提供的 `_herdr`，仅在没有注册且命令可用时执行 `herdr completion zsh`。

不为 Herdr 单独创建 `~/.zfunc`。如果环境变量 `HERDR_ENV=1` 存在，Agent 已经在 Herdr pane 内运行，不要再次启动嵌套的 `herdr`。此时读取 Herdr skill，并使用 CLI 或 socket API 操作现有 session。

人类首次使用 Herdr 时，先说明 session、workspace、tab、pane 和 agent 的关系，再介绍鼠标操作和键盘 prefix。不要猜测配置键、快捷键或 CLI 参数，先查看官方文档。

参考资料：

- Herdr Agent guide <https://herdr.dev/agent-guide.md>
- Herdr CLI reference <https://herdr.dev/zh-cn/tui/docs/cli-reference/>
- Herdr configuration <https://herdr.dev/tui/docs/configuration/>

## 验证与交付

修改后至少运行：

```sh
./tests/test.sh
./doctor.sh
```

对模板单独检查：

```sh
chezmoi -S starter execute-template < starter/dot_zprofile.tmpl | zsh -n
chezmoi -S starter execute-template < starter/dot_zshrc.tmpl | zsh -n
```

最终报告应包含修改的文件、测试结果、未执行的破坏性操作和仍需用户决定的冲突。不要把“命令可执行”当作“配置已同步”，也不要把 Codex 自带的工具路径当作用户环境的安装结果。
