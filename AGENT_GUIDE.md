# terminal-setup Agent 同步指南

这份指南给负责配置、检查或维护终端环境的 Agent 使用。它把 Home、chezmoi 源状态和 `terminal-setup` 公共 starter 的边界固定下来，避免把缓存、凭据或个人应用误写入公共配置。

## 工作模型

项目有三个状态层：

- **Home 状态**：当前用户正在使用的 `~/.zshrc`、`~/.Brewfile` 和 `~/.myshell`。
- **chezmoi 源状态**：通常位于 `~/.local/share/chezmoi`，由 Git 管理，可能包含模板和加密文件。
- **terminal-setup starter**：本仓库的公共、无凭据基线，位于 `starter/`。

Home 与私人 chezmoi 源状态负责恢复个人环境。`terminal-setup` 只收录可复用的公共基线。个人应用、私有 tap、Cask、供应商配置、OAuth 会话、机器路径、Node 安装目录、pnpm store 和项目依赖都留在私人状态或应用自身状态中。

## 每次任务先做检查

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

## Herdr 配置

Herdr 是持久化终端工作区和 Agent 状态管理器。macOS starter 通过 Homebrew 安装它。Zsh 补全直接从 CLI 生成并加载，保持与 fzf 相同的配置风格：

```zsh
if command -v herdr >/dev/null 2>&1; then
    source <(herdr completion zsh)
fi
```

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
