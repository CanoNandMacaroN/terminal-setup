# Zsh 命令补全

[返回 README](README.md#zsh-命令补全) · [English](ZSH_COMPLETION_EN.md)

新装一个 CLI 后，先在新终端试按 Tab。以 `herdr compl<Tab>` 为例，如果能补成 `herdr completion`，就不必再往启动文件追加同一份脚本。

## 一、检查谁在处理 Tab

在有问题的交互式 Zsh 中执行以下命令。

```zsh
command -v herdr
print -rl -- $fpath
print -r -- "${_comps[herdr]:-未直接注册}"
whence -v _herdr
bindkey '^I'
```

- `PATH` 用于找程序，`fpath` 是 Zsh 查找函数的目录数组，与字符串形式的 `FPATH` 关联。普通 Shell 函数也可以使用这个目录列表。
- `compinit` 根据补全文件头建立映射。例如文件 `_herdr` 的首行 `#compdef herdr` 将命令关联到这个函数。看到 `autoload` 表示函数可以在首次使用时加载。
- `_comps` 可以查询直接注册的函数名。脚本也能调用 `compdef` 动态注册，例如 pnpm 的函数名可能是 `_pnpm_completion`。模式匹配和通用文件补全不一定出现在直接映射里。
- `bindkey '^I'` 显示 Tab 的处理函数。fzf 可以接收 Tab 再转交 Zsh。灰色行内建议由 autosuggestions 负责，匹配样式由 `zstyle` 控制。

<a id="completion-setup"></a>

## 二、最终配置与跨平台验收

[登录模板](starter/dot_zprofile.tmpl)准备命令路径。[交互模板](starter/dot_zshrc.tmpl)先整理 `fpath`，再初始化补全，最后按需注册 CLI 的补全。

### 第一步：在初始化之前准备搜索路径

`typeset -U PATH path FPATH fpath` 让重复加入的路径只保留第一次出现的位置。下表中的 Homebrew 目录相对于安装前缀，适用于不同架构和自定义前缀。

| 环境 | 如何发现补全 |
| --- | --- |
| 系统 Zsh | 沿用系统路径，例如 Git 和 SSH 的补全 |
| Homebrew | 优先复用 `HOMEBREW_PREFIX`，找不到时查询 `brew --prefix`。将已有的 `share/zsh/site-functions` 加入路径，额外的 `opt/zsh-completions/share/zsh-completions` 集合放在末尾 |
| Linux / WSL | 优先使用存在的 `$PIXI_HOME/completions/zsh`，没有 Homebrew 也会运行 `compinit` |
| 原生 Windows | 使用 PowerShell，以上 Zsh 模板不应用到该平台 |

当公式的 `opt` 目录存在时，模板会去掉从旧会话继承的 `$HOMEBREW_PREFIX/share/zsh-completions`，避免扫描两次同一组文件。它保留包自带的 `share/zsh/site-functions`，也不修改文件系统权限。

### 第二步：只初始化一次，保留缓存检查

以下是模板中的实际分支。合并到私人配置时，替换旧的 `compinit -C`，避免在不同插件中重复初始化。

```zsh
# Zsh completion system
autoload -Uz compinit
if [[ -t 0 && -t 1 ]]; then
    compinit
else
    # Skip insecure entries without prompting on SSH protocol streams.
    compinit -i
fi
```

标准输入、输出都连接终端时，普通 `compinit` 可以提示权限问题。SSH 启动器有时使用交互参数却没有终端，此时 `-i` 会忽略不安全的条目，避免向协议输入流提问。两条路径都检查补全文件数量并复用缓存。fzf 的按键绑定同样只在连接终端时加载。

### 第三步：只补齐缺少的注册

- **Herdr** 已注册时按需加载包提供的文件。缺少注册且本机有该命令时，用 `herdr completion zsh` 生成补全。
- **pnpm** 在 fnm 和 pnpm 路径准备好之后检查注册。需要生成脚本时，子进程在项目目录外运行，避免触发项目指定的 pnpm 版本切换。已有的 `pn` 补全会保留。若只有 pnpm 注册且有 `pn` 命令，则复用 pnpm 的处理函数。
- **验证** 可分别试 `pnpm inst<Tab>`、`pn inst<Tab>` 和项目内的 `pnpm run <Tab>`。最后一项需在含 scripts 的项目中检查。补全函数可能在按键时读取项目，所以候选项随目录变化。

### 验收与维护

从仓库根目录运行下列测试。脚本在临时 Home 中渲染模板并模拟 CLI，无需安装 Herdr，也不会改写当前用户的配置。

```sh
bash tests/zsh-completion.sh
```

| [回归测试](tests/zsh-completion.sh)中的场景 | 预期结果 |
| --- | --- |
| macOS 模板，已有 Herdr 和 pnpm 补全 | 不再调用生成命令，`pn` 可复用 pnpm 的处理函数 |
| 已存在缓存，再新增一个补全文件 | 下一次启动发现新命令，无需手动删缓存 |
| Linux 模板，无 Homebrew，Pixi 已注册 `pn` | 两个缺少补全的 CLI 各生成一次，Pixi 原有的 `pn` 处理函数保持不变 |

测试覆盖注册逻辑。还应在目标终端按 Tab，确认真实候选项和按键绑定。已有私人源可按上述顺序合并 [Zsh 模板](starter/dot_zshrc.tmpl)，保留原有路径和别名。用 `chezmoi diff ~/.zshrc` 预览，确认后运行 `chezmoi apply --exclude scripts ~/.zshrc` 和 `chezmoi verify ~/.zshrc`。新开两个终端，分别检查首次加载和缓存复用。

## 三、排查新装命令没有补全

1. 先看程序、补全文件和对应目录是否存在。只有登录终端正常时，对比 `zsh -lic 'print -rl -- $fpath'` 与 `zsh -ic 'print -rl -- $fpath'`。普通 `zsh -c` 不读取交互配置。
2. 在真实终端执行 `autoload -Uz compaudit && compaudit`，检查列出的目录和父目录的权限。避免递归修改整个安装前缀。没有终端时模板使用 `compinit -i`，跳过不安全的条目，避免在 SSH 输入流中提问。
3. 普通 `compinit` 复用 `.zcompdump`，文件数量变化时会刷新注册。相同数量的文件替换或首行变化可能需要重建缓存。先用 `autoload -Uz compinit && compinit -w` 查看原因。确认路径和权限正确后，必要时备份当前缓存并开启新会话。

```zsh
dump=${_comp_dumpfile:-${ZDOTDIR:-$HOME}/.zcompdump}
if [[ -f "$dump" ]]; then
    mv -i -- "$dump" "$dump.bak.$(date +%Y%m%d%H%M%S)"
fi
exec zsh -l
```

chezmoi 管理软件清单、启动模板和个人编写的函数。由包管理器安装的补全和运行时缓存留在本机。已有私人仓库需要合并模板变更，重跑安装程序会复用原来的源。

参考 [Zsh 补全系统](https://zsh.sourceforge.io/Doc/Release/Completion-System.html)、[Homebrew 补全](https://docs.brew.sh/Shell-Completion) 和 [pnpm 补全](https://pnpm.io/completion)。
