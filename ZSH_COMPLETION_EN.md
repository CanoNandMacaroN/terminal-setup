# Zsh command completion

[Back to README](README_EN.md#zsh-command-completion) · [中文](ZSH_COMPLETION.md)

After installing a CLI, try Tab in a new terminal. If `herdr compl<Tab>` already produces `herdr completion`, another copy of the same script adds startup work without improving the result.

## 1. Identify the Tab handler

Run these checks in the affected interactive Zsh session.

```zsh
command -v herdr
print -rl -- $fpath
print -r -- "${_comps[herdr]:-no direct registration}"
whence -v _herdr
bindkey '^I'
```

- `PATH` locates executables. The `fpath` array and its string counterpart `FPATH` locate Zsh functions, including ordinary shell functions.
- `compinit` reads completion file headers. For example, `#compdef herdr` in the file `_herdr` associates that function with the command. An autoloaded function can wait until first use to load its body.
- `_comps` shows direct registrations. Scripts can also use `compdef` to register functions like `_pnpm_completion` at runtime. Patterns and generic file completion may work without a direct entry.
- `bindkey '^I'` identifies the Tab handler. fzf can handle the keystroke and delegate to Zsh. Autosuggestions supplies inline suggestions, while `zstyle` controls matching.

<a id="completion-setup"></a>

## 2. Final configuration and cross-platform checks

The [login template](starter/dot_zprofile.tmpl) prepares executable paths. The [interactive template](starter/dot_zshrc.tmpl) prepares `fpath`, initializes completion and then fills in missing CLI handlers.

### Step 1. Prepare search paths before initialization

`typeset -U PATH path FPATH fpath` keeps the first occurrence of each path. Homebrew paths below are relative to the installation prefix so the same logic works across architectures and custom installations.

| Environment | How Zsh finds completion files |
| --- | --- |
| System Zsh | Keep standard directories for commands such as Git and SSH |
| Homebrew | Use `HOMEBREW_PREFIX` or query `brew --prefix`. Include the existing `share/zsh/site-functions` directory and append the optional `opt/zsh-completions/share/zsh-completions` collection last |
| Linux / WSL | Prefer `$PIXI_HOME/completions/zsh` when present. Run `compinit` even without Homebrew |
| Native Windows | Use PowerShell. The starter excludes Zsh templates on this platform |

When the formula’s `opt` directory exists, the template removes the inherited legacy `$HOMEBREW_PREFIX/share/zsh-completions` entry to avoid scanning the collection twice. It keeps the package-provided `share/zsh/site-functions` directory and leaves filesystem permissions unchanged.

### Step 2. Initialize once and keep cache checks

The template uses the following branch. When merging it into a private configuration, replace the old `compinit -C` call and check that plugins do not run initialization a second time.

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

With both standard input and output connected to a terminal, ordinary `compinit` can prompt about permission issues. Some SSH launchers request interactive mode without a terminal. In those sessions, `-i` skips insecure entries without prompting on the protocol stream. Both paths check the file count and reuse the cache. fzf key bindings also require a terminal.

### Step 3. Fill in missing registrations only

- **Herdr** uses its packaged handler when registered. Otherwise, if the CLI is installed, the template loads the output of `herdr completion zsh`.
- **pnpm** is checked after fnm and pnpm paths are ready. If generation is needed, the subprocess runs outside the project to avoid selecting a project-pinned pnpm during startup. An existing `pn` handler is preserved. When only pnpm is registered and `pn` is available, the alias can reuse its handler.
- **Verify** with `pnpm inst<Tab>`, `pn inst<Tab>` and `pnpm run <Tab>` inside a project with scripts. Candidates can change by directory because completion functions can query the project when Tab is pressed.

### Verification and maintenance

Run this test from the repository root. It renders templates in a temporary home with stand-in CLIs. It requires no Herdr installation and leaves your configuration untouched.

```sh
bash tests/zsh-completion.sh
```

| Scenario in the [regression test](tests/zsh-completion.sh) | Expected result |
| --- | --- |
| macOS templates with packaged Herdr and pnpm handlers | Neither generator runs. The `pn` command can reuse the pnpm handler |
| A new completion file appears after the cache was created | The next shell discovers the new command without manual cache removal |
| Linux template without Homebrew and with a Pixi handler for `pn` | Each missing CLI handler is generated once. The existing Pixi handler for `pn` stays in place |

The test checks registrations. Try Tab in the target terminal as well to verify real candidates and key bindings. For an existing private source, merge the [Zsh template](starter/dot_zshrc.tmpl) in the order above and preserve personal paths and aliases. Preview with `chezmoi diff ~/.zshrc`. After reviewing the diff, run `chezmoi apply --exclude scripts ~/.zshrc` and `chezmoi verify ~/.zshrc`. Open two fresh terminals to check startup and cache reuse.

## 3. Troubleshoot missing completions

1. Check the executable, completion file and directory first. If only login terminals work, compare `zsh -lic 'print -rl -- $fpath'` with `zsh -ic 'print -rl -- $fpath'`. Plain `zsh -c` skips interactive configuration.
2. In a terminal, run `autoload -Uz compaudit && compaudit` and inspect the listed directories and their parents. Avoid recursive permission changes to the installation prefix. Without a terminal, the template runs `compinit -i` to skip insecure entries without prompting on SSH input streams.
3. Ordinary `compinit` reuses `.zcompdump` and refreshes registrations when the file count changes. Replacements or header changes with the same file count may need a rebuild. Diagnose with `autoload -Uz compinit && compinit -w`. Once paths and permissions are correct, back up the active cache and open a new session if needed.

```zsh
dump=${_comp_dumpfile:-${ZDOTDIR:-$HOME}/.zcompdump}
if [[ -f "$dump" ]]; then
    mv -i -- "$dump" "$dump.bak.$(date +%Y%m%d%H%M%S)"
fi
exec zsh -l
```

Keep manifests, startup templates and personal functions in chezmoi. Leave package-owned files and generated caches on the machine. Merge template changes into existing private repositories because the installer reuses their source.

See the [Zsh completion system](https://zsh.sourceforge.io/Doc/Release/Completion-System.html), [Homebrew shell completion](https://docs.brew.sh/Shell-Completion) and [pnpm completion](https://pnpm.io/completion).
