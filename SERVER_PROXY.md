# 共享服务器上的代理与远程 IDE 统一方案

**目标**　每个新启动的下载任务都能按需使用本账号的代理。代理停止或端口易主时，不再给新进程写入失效地址。要求走代理的任务不得偷偷切换到直连。交互终端、远程安装器和常驻 IDE 服务分别验证。

## 快速开始

普通安装不接管代理。以下命令仅安装当前 Linux/WSL 账号的可选模块，无需 sudo。运行前准备好 uv，并确认本机已有通过用户级 systemd 管理的 `mihomo.service`。安装器用独立的 Python 3.9+ 虚拟环境安装 PyYAML，首次安装可能需要下载依赖。模块不安装 Clash，不启动服务，不改端口，也不会自动改写私人启动文件。

```sh
./server-setup.sh --proxy --dry-run
./server-setup.sh --proxy
~/.local/bin/terminal-proxy status
```

**先试单个任务**。如果 `~/.local/bin` 尚未加入 PATH，请使用上面的完整路径。以下示例要求设置一个不含凭据、允许访问的测试 URL。只在允许直连时使用 `auto` 或 `off`。

```sh
terminal-proxy required -- curl -fsSL --max-time 30 -o /dev/null "${TARGET_URL:?set TARGET_URL}"
terminal-proxy auto -- curl -fsSL --max-time 30 -o /dev/null "$TARGET_URL"
terminal-proxy off -- curl -fsSL --max-time 30 -o /dev/null "$TARGET_URL"
terminal-proxy inherit -- sh -c 'printf "Shell PID %s\n" "$$"'
```

**再决定是否接入新会话**。从仓库根目录运行 `./server-setup.sh --proxy --auto`，然后打开新 SSH 会话。只有明确允许在检查失败时直连的账号才应选此方式。恢复只使用命令启动器的方式可执行 `./server-setup.sh --proxy --disable`，再重开相关会话。重复安装会保留已启用的自动模式。

**已有私人配置**。新的 starter 已有下列入口。旧版源若没有它，将下面一段合并到受管 `.zshenv` 和确实会被加载的 `.bashrc`，放在提前返回或切换 Shell 之前。Bash 已使用本项目受管块时，请合并 [.chezmoitemplates/bash-ssh.sh](starter/.chezmoitemplates/bash-ssh.sh) 的改动并应用钩子，避免重复加载。不要覆盖 IDE 自带的 `BASH_ENV`。安装器若报告缺少入口，命令启动器仍可单独使用。

```sh
if [[ -r "$HOME/.local/share/terminal-setup/proxy/auto.sh" ]]; then
    . "$HOME/.local/share/terminal-setup/proxy/auto.sh"
fi
```

**旧端口迁移**。自动模式会保留未标记的自定义代理，无法凭地址判断它是否已经失效。若 `status` 显示 `unmanaged=yes`，先找出原来的导出位置。例如私人 `.zshenv` 中给 HTTP、HTTPS 或 ALL 设置固定回环端口的默认值。保留备份，在一个临时子 Shell 中清理旧变量并验证受控下载。确认生效后，只移除已定位的旧默认值，重启继承了它们的 IDE 服务。若要单独启动内核而不导出变量，在支持该命令的版本中使用 `clashctl start`。

```sh
(
    unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY
    terminal-proxy status
    terminal-proxy required -- curl -fsSL --max-time 30 -o /dev/null "${TARGET_URL:?set TARGET_URL}"
)
```

有内网绕行需求时先检查 `no_proxy` 和 `NO_PROXY`。不要为了让测试通过而移除必须遵守的绕行策略。

## 1. 一个问题，四种表现

同一账号下，服务状态、端口归属和进程拿到的代理地址可能各不相同。判断故障时，先确定出问题的是哪个进程，再从它所在的主机或容器反查。

| 现象 | 已知事实 | 应对 |
| --- | --- | --- |
| Clash 显示运行，流量却去了别人的实例 | [历史案例](RECOMMENDATIONS.md#clashctl)中，另一账号先占用 7890 和 9090，本账号改到 7891 和 9092 | 同时核对代理端口、控制端口和进程归属。历史端口不能当作其他机器的默认值 |
| `clashctl on` 报无法连接总线 | 那次 SSH 会话缺两个变量，账号的用户总线套接字已存在 | 恢复会话环境，再单独确认服务能否启动 |
| CodeBuddy 报 `ECONNREFUSED` | 服务已停，私人 `.zshenv` 仍给新进程注入 7891，当次配置请求直连成功 | 清理失效的默认值，让允许直连的客户端在干净环境启动 |
| Antigravity Hub 更新极慢 | 用户报告与[非交互下载记录](AGENT_GUIDE.md#终端能下载agent-或-ssh-下载仍慢反复重试)吻合。提交 `6815f8f` 没有记录产品名或实际启动命令 | 先确认更新器运行在哪一端、由谁启动，再验证下载链路。不能仅凭终端测速认定原因 |

隔离复现使用 Linux starter、临时 HOME 和模拟的私人 `.zshenv`。仅在该文件添加默认代理时，`zsh -c` 和交互 Bash 中转后的 `sh -s` 得到了代理。非交互 Bash 即使加载了受管 `.bashrc`，其 `sh -s` 也没有得到代理，改由父进程导出后才拿到。另一次测试中，`proxy_off` 之后的新 Zsh 又读回了固定默认值。这验证了环境传递机制，未重放真实的 Hub 下载。

## 2. 如何选择网络路径

`terminal-proxy MODE -- COMMAND [ARG ...]` 只给本次命令及其子进程准备环境。启动器用 `exec` 保留参数、输入流和退出码。自动模式由 Bash 和 Zsh 共享，显式任务选择优先于新会话的默认策略。

| 模式 | 本账号实例已验证 | 已停、端口冲突或无法验证 |
| --- | --- | --- |
| `inherit` | 保持调用方代理变量 | 保持原值，不做检测 |
| `auto` | 注入经过验证的本机代理 | 清除本模块上次导出且值未变的代理，允许直连。两种情况下均尊重未受管的代理 |
| `required` | 检查通过才启动命令 | 返回 125，目标命令不会执行。存在外部代理或非回环绕行项时也拒绝启动 |
| `off` | 清除大小写 HTTP、HTTPS 和 ALL 代理变量，传递禁用标记 | 同左，不停止服务 |

[检测器](server-proxy/probe.py)只检查本机。它向用户级 systemd 查询主进程，核对用户、网络命名空间、可执行文件和 `-f` 指向的绝对路径。它使用 YAML 解析器读取本账号的运行文件，限制为 8 MiB。只支持 `mixed-port` 提供的 HTTP 与 SOCKS 混合代理。配置有 TCP `external-controller` 时还检查控制端口。代理地址固定使用 IPv4 回环，端口取自实际配置，不猜常用端口。

通过 Linux 的 TCP 监听表、UID 和主进程打开的套接字核对归属，再次确认服务 PID 未变。探测设置两秒总时限，结果不落盘。自动模式在新 Shell 中会重新检查。不支持用户级 systemd、进程信息不可读、配置格式不支持或服务由包装进程托管时，视为无法确认。禁止直接把控制端口当成代理。

[环境处理](server-proxy/proxy.sh)同步大小写两组代理变量，合并绕行列表和本机地址。它用 `TERMINAL_PROXY_MANAGED_PORT` 跟踪由模块生成的值。检测到手动修改时保留外部值，避免混用两个实例。启用自动模式后，starter 的 `proxy_off` 会向子 Shell 传递 `TERMINAL_PROXY_DISABLED=1`，`proxy_on` 恢复检查。独立会话仍按安装时的选择启动。Zsh 中显式设置的 `TERMINAL_PROXY_URL` 是私人手动覆盖，不经过自动检测。

**保证范围**。`required` 是启动前检查。它无法强制不读取环境变量的应用使用代理，无法保证远端转发正常，也无法阻止启动后服务崩溃或端口易主。严格禁止直连的场景还需网络层限制和支持相应策略的客户端。避免用全局 `NO_PROXY=*` 或关闭 TLS 校验来掩盖故障。

### 读懂 terminal-proxy status

| 输出 | 下一步 |
| --- | --- |
| `startup=auto` | 已安装自动入口。再核对实际 Shell 是否加载，不能仅凭此项认定应用已走代理 |
| `mihomo=ready:端口` | 本次检查确认了本机监听归属。继续用真实请求验证上游 |
| `inactive` / `manager-unavailable` | 分别检查服务状态和用户总线，处理方法见下方 |
| `port-conflict` / `not-listening` | 检查代理端口、控制端口和服务日志，避免借用他人的监听 |
| `unverified` / `timeout` / 配置错误 | 检查主进程、文件路径和模块依赖。不要通过固定回环地址跳过检查 |
| `unmanaged=yes` / `case-conflict` | 排查环境中手动设置的代理或大小写冲突。状态输出不显示代理 URL |
| `managed-marker=stale` | 当前进程继承的模块地址已经失效。重新启动目标或用启动器重新判定 |

## 3. 把策略放到真正的入口

| 入口 | 推荐接入点 | 验收重点 |
| --- | --- | --- |
| 交互 Zsh | `.zshrc` 提供开关，让显式选择影响当前 Shell 和后续子进程 | 关闭后再开子 Shell 保持关闭，手动开启后可以恢复 |
| Zsh 非交互 / 登录命令 | `.zshenv` 仅加载轻量、静默的公共逻辑，尊重 `ZDOTDIR` | `zsh -c` 和 `zsh -lc` 不依赖交互插件 |
| SSH 外层 Bash | 确认实际读取 `.bashrc` 后，在提前返回和交互中转之前加载同一逻辑 | `bash -ic` 仍保留原命令和输入，普通非交互 Bash 仍运行 Bash |
| 普通非交互 Bash | 首选父进程导出。确有需要才在本账号可控的 `BASH_ENV` 入口合并 | 不覆盖 IDE 已有的 `BASH_ENV`，不修改厂商升级会替换的脚本 |
| SSH 内层 `sh -s` | 由外层登录 Shell 或实际远程启动器导出 | 内层不能依赖 `.zshrc`。外层没读启动文件时，改接启动器，别强制切换 Shell |
| 常驻 IDE、Agent、tmux | 在创建常驻进程的入口应用策略，必要时在下载子进程启动前重新判定 | 已运行的父进程不会从新终端倒收变量。保存工作后仅重启受影响的进程，确认 PID 和环境已更新 |

优先按任务接入。如果安装器不可定制，而入口确实经过 SSH Shell，可由该账号显式启用 SSH 自动模式。默认安装不会启动探测。只有选择自动模式后，新 Shell 才会做一次限时本机检查，不会发起外部网络请求或调用交互式 `clashctl on`。需要强制代理时必须控制实际下载入口，单靠启动文件无法提供这个保证。

- **CodeBuddy**。先确认远端扩展进程的实际配置和继承环境。若允许直连且目标实测可达，可让该进程直连或使用自动模式。需要代理时走同一判定。不要把一次配置接口返回 200 推广到全部接口。
- **Antigravity Hub**。优先检查更新日志、下载进程的父进程和运行主机。若由本地客户端先下载再上传，服务器 Shell 的修改不会改变本地下载速度。若由远程引导命令下载，接外层 SSH。若由常驻 Hub 自己下载，接 Hub 启动器。用实际更新包是否完成、耗时和实际连接判定是否恢复。

## 4. 迁移顺序与现场验证

1. **留基线**。记录账号的登录 Shell、`/bin/sh` 指向、下载进程及父进程、当前服务状态和端口归属。用 `chezmoi source-path` 找受管源，备份私人配置和未受管的启动文件。只记录代理变量名，不粘贴配置全文、订阅地址、控制密钥或带签名的下载 URL。
2. **先恢复服务管理**。按 [README](README.md#ssh用户级-systemd-与-clashctl) 合并已有改动。已有私人源不会因重跑安装器自动更新。新会话中先排查总线，再按需启动自己的服务，核实监听归属。没有用户级 systemd 的环境保留其原有管理方式。
3. **先接通下载，再撤旧值**。用单次任务环境验证目标下载。先让实际更新入口取得已验证的代理，确认新会话也有效。再移除已定位的私人固定默认值，检查 `.zshenv`、`.bashrc`、登录文件、IDE 启动器和已有会话注入设置。保留无关配置。不能控制入口时，保留可回退路径，并把该入口标为尚未解决。
4. **刷新常驻进程**。保存工作，重启受影响的远程服务或更新器，再建立新连接。不要批量停止共享主机的服务或删除下载锁、可用旧版本。
5. **分阶段启用**。先用一个账号完成下方验收，再决定其他账号是否启用。回退时撤销接入点、恢复备份并重启对应进程。端口已易主时不要恢复指向它的旧值。

### 现在可执行的只读检查

在受影响的 Linux 终端分别运行。没有 systemd 或未安装对应工具时跳过该项。检查日志和监听结果时只在本机核对相关行。

```sh
getent passwd "$(id -un)" | cut -d: -f7
readlink -f /bin/sh
test -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus" && echo 'bus socket present'
systemctl --user is-active mihomo
clashctl status
ss -lntpe
```

从客户端对比真实非交互入口。先将 `SSH_HOST` 设为已有 SSH 主机别名。输出为空仅表示这一层没有匹配变量。

```sh
ssh "${SSH_HOST:?set SSH_HOST first}" 'sh -s' <<'SH'
env | awk -F= 'tolower($1) ~ /^(http|https|all|no)_proxy$/ {print $1}'
SH
```

在服务器上用自己的实际下载进程 PID 检查启动环境。它不反映应用随后在内存中修改的设置，也不能单独证明流量走了代理。

```sh
ps -o pid,ppid,comm -p "${PID:?set PID first}"
tr '\0' '\n' < "/proc/$PID/environ" |
    awk -F= 'tolower($1) ~ /^(http|https|all|no)_proxy$/ {print $1}'
```

按[下载排障步骤](AGENT_GUIDE.md#服务器安装与下载排障)对照目标请求、实际连接和文件增长。检查输出之前确认命令返回成功，避免把无法读取环境误判成没有变量。

## 5. 交付验收

| 场景 | 通过标准 |
| --- | --- |
| 未安装 Clash、无用户总线、已有自定义总线 | 安静启动，不伪造服务状态，不覆盖已有配置 |
| 总线存在但变量缺失 | Bash 和 Zsh 的子进程得到正确变量，真实服务器能查询用户服务 |
| 端口被他人占用、服务 active 但绑定失败 | 拒绝自动采用该监听，不换到其他猜测端口 |
| 本实例换端口或重启 | 新任务使用新端口，旧地址不再注入，旧进程单独验证 |
| 上游故障、服务停止、用户显式关闭 | 允许直连的任务按策略处理，必须代理的任务明确失败，关闭后子 Zsh 不复开 |
| 已有私人代理、大小写冲突、绕行规则 | 无静默覆盖、无协议混用、无凭据回显 |
| 非交互 Bash、Zsh、SSH 管道 | 代理按策略继承，标准输入、输出、参数和退出码不变 |
| CodeBuddy 和 Antigravity Hub | 保存两条独立证据。前者真实请求成功，后者实际更新完成，记录所用路径、大小与耗时 |

从仓库根目录运行以下检查。Shell 测试使用临时 HOME 和模拟判定结果，另用真实 curl 向本机回环测试代理发送请求。Python 测试验证配置、进程与 TCP 监听表，Linux 会额外检查真实监听。真实服务与 IDE 仍需在目标机器验收。

```sh
bash tests/user-session.sh
bash tests/bash-ssh.sh
bash tests/server-proxy.sh
"$HOME/.local/share/terminal-setup/proxy/venv/bin/python" -B server-proxy/test_probe.py -v
```

## 参考依据

启动文件与环境继承规则见 [GNU Bash](https://www.gnu.org/software/bash/manual/html_node/Bash-Startup-Files.html)、[Zsh](https://zsh.sourceforge.io/Doc/Release/Files.html)、[Linux environ(7)](https://man7.org/linux/man-pages/man7/environ.7.html) 和 [pam_systemd](https://www.freedesktop.org/software/systemd/man/latest/pam_systemd.html)。
