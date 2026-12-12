---
name: zsh-config
description: Conventions for adding or changing shell config in this dotfiles repo, which lives in config/zsh.d/*.zsh. Covers functions, aliases, wrappers, exported env vars, PATH changes and per-tool setup. Use before writing or editing any file in config/zsh.d/, or when asked to add a shell function, alias or env var to the shell config.
---

# Writing zsh config in this repo

All interactive shell config lives in `config/zsh.d/`, which is symlinked to `~/.config/zsh.d` (`$ZDOTDEEDIR`). Edits are live in the next shell. Follow the rules below; the existing files aren't all consistent, so don't copy a pattern just because one file uses it.

## Load order decides where code goes

`config/zsh/.zshrc` sources every `$ZDOTDEEDIR/*.zsh` in `LC_COLLATE=C` order, in **interactive shells only**. Scripts and non-interactive shells never see anything defined here. Settings that scripts need belong in `dotfiles/.zshenv`.

| Prefix | Loads | Holds |
|---|---|---|
| `__*.zsh` | first | Namespaced helper libraries (`chk::`, `echo::`, `tui::`, `alias::`, `pkg::`, `zsh::`). Helpers only, no tool setup. |
| `_*.zsh` | next | Setup that later files depend on: PATH (`_local.zsh` adds `~/bin` and `~/.local/bin`), `_brew.zsh`, `_mise.zsh`. |
| `<tool>.zsh` | middle | One file per tool, named after the tool. Add to the tool's existing file if there is one. |
| `Ω_*.zsh` | last | Prompt, personal shortcuts, `Ω_finalize.zsh`, then `Ω_overrides.zsh`, which must stay last. |

If a guard checks for a command, the file that puts that command on PATH must sort **earlier**. For example, a check for something in `~/.local/bin` only works because `_local.zsh` sorts before the tool files. To check a file's position:

```sh
LC_COLLATE=C zsh -fc 'print -l ~/.config/zsh.d/*.zsh(:t) | grep -nE "^(_local|<tool>)\.zsh"'
```

## Use the repo's helpers

They're defined in `config/zsh.d/__*.zsh` and always loaded before the tool files.

- **Command checks:** always `chk::command "<name>"`. Never `$+commands[...]`, `command -v`, `which`, `type` or `hash`. `chk::command` also matches functions and aliases.
- **Other checks:** `chk::file`, `chk::dir`, `chk::empty`, `chk::number`, `chk::defined` (function exists), `chk::osx`, `chk::linux`, `chk::debian`, `chk::ubuntu`, `chk::git`. Prefer these to raw `[ -f ]` / `uname` tests.
- **Aliases that must not clobber an existing command:** `alias::new '<name>' '<value>'`. It does nothing if `<name>` already exists.
- **Messages from functions:** `tui::error`, `tui::warn`, `tui::info` and `tui::ok` print tagged, coloured text to stderr. `echo::red`, `echo::green` and the other colours print plain colour to stderr.
- **Never call `tui::die` (or `exit`) in a zsh.d function.** It runs `exit 1`, which closes the user's interactive shell. Use `return 1`.

## Style

```zsh
# <tool>: one line on what it is, if not obvious
# <upstream URL, if useful>

if chk::command "<tool>"
then
  export SOME_VAR="value"

  alias t='<tool>'

  <tool>::thing() {
    local arg="${1:-}"
    if chk::empty "$arg"
    then
      tui::error "usage: <tool>::thing <arg>"
      return 1
    fi
    command <tool> do-thing "$arg"
  }
fi
```

- Wrap the whole file in `if chk::command "<tool>"` so nothing is defined when the tool isn't installed. Put `then` on its own line, as most files here do.
- Define functions as `name() {`, without the `function` keyword.
- Indent with 2 spaces (`.editorconfig`).
- Declare every variable inside a function `local`. Some older files, such as `mfa.zsh`, leak globals; don't copy them.
- Double-quote expansions and the argument to `chk::command`.
- To wrap a command under its own name (a function called `foo` that shadows the program `foo`):
  - guard the definition with `chk::command "foo"`
  - call the real program with `command foo`, or through a launcher that resolves it from PATH (`env`, `op run`), so the function doesn't call itself
  - fail closed: if something the wrapper needs is missing, `return 1` with a `tui::error` message instead of quietly running the program unwrapped
- Refer to config with `$XDG_CONFIG_HOME/<tool>/...`, never a hardcoded `~/.config` or a path inside the repo. Files that need to be versioned go in `config/<tool>/`, which `make configlink` links to `~/.config/<tool>`.

## Secrets and 1Password

- Token files such as `$XDG_CONFIG_HOME/github/token` hold `op://` secret references, which get exported as-is (e.g. `GH_TOKEN`, `GITLAB_TOKEN`, `FORGEJO_TOKEN`). Don't print or read their contents.
- `op run` resolves **every** `op://` value in the environment, not only those in `--env-file`. Unset the ones the child shouldn't get; `claude.zsh` shows how.
- For programs that need a terminal, `op run` must use `--no-masking`. With masking on, stdout is piped and the program loses its terminal (tested: `stdout-notty`).
- Every `op` call that touches a secret shows the user a 1Password approval prompt. Ask before running one, and run exactly one per approval.

## Verify before reporting done

1. Syntax: `zsh -n config/zsh.d/<file>.zsh`
2. Load test in a clean environment. Source the helpers, the earlier files the code depends on, and then the file itself:

   ```sh
   D=~/.config/zsh.d
   env -i HOME="$HOME" TERM="$TERM" zsh -fc "eval \"\$(/usr/libexec/path_helper -s)\"; source ~/.zshenv; for f in $D/__*.zsh; do source \$f; done; source $D/_local.zsh; source $D/<file>.zsh; whence -w <name>"
   ```

   Don't source the whole directory to test. `op.zsh` runs `op signin`, which shows a biometric prompt, and other files have side effects.
3. Test the behavior without real side effects: put a stub script named like the real command in the scratchpad, put that directory first on `PATH` for the test, and check the arguments and environment the stub receives.
4. Test the not-installed path too: run the load test with a `PATH` that doesn't include the tool, and confirm nothing is defined (`whence -w <name>` prints `none`).
