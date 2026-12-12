# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Workstation provisioning and dotfiles for macOS. Config files are **symlinked** from this repo into `$HOME` rather than copied or generated, so edits here are live on the machine (rationale in `docs/nix/README.md`). Architecture decisions are recorded with adr-tools in `docs/adr/` (`.adr-dir`).

## Commands

- `make bootstrap`: create all symlinks (`binlink`, `configlink`, `dotlink`, `liblink`) and point global git config at the linked files (`gitconfig`). `install.sh` just runs this.
- `make test`: run the bats suites (`bats test/`). Single file: `bats test/src_init.bats`. Single test: `bats -f '<name regex>' test/src_init.bats`.
- `make flake`: `nix-darwin switch` for the flake output named after `$(hostname)`. `flake.nix` only defines `Palolo-MBP` and `coderonin`, both for user `russellsherman`.
- `Brewfile`: no Makefile target or script references it. It's applied by hand.

## Symlink layout (Makefile)

| Source | Linked to |
|---|---|
| `bin/*` (except `bootstrap`, `uninstall`) | `~/.local/bin/` |
| each top-level dir and file in `config/` | `$XDG_CONFIG_HOME/` (`~/.config`) |
| `dotfiles/.*` | `~/` |
| `lib/*.sh` | not linked: the `liblink` loop is commented out |

Every new top-level directory under `config/` becomes `~/.config/<name>` the next time `make configlink` runs. Choose names with that in mind.

## Zsh load chain

1. `dotfiles/.zshenv` (linked to `~/.zshenv`, all shells) sets `XDG_CONFIG_HOME`, `XDG_DATA_HOME=~/.data`, `ZDOTDIR=~/.config/zsh` and `ZDOTDEEDIR=~/.config/zsh.d`.
2. `config/zsh/.zshrc` (interactive shells only) sources every `$ZDOTDEEDIR/*.zsh` with `LC_COLLATE=C`.
3. Because of that sort order, the `__*.zsh` files (`__checks`, `__echos`, `__funcs`, `__colors`, ...) load first. They define namespaced helpers such as `chk::command`, `chk::defined`, `echo::red` and `alias::new`, which the later files rely on.
4. The rest of `config/zsh.d/` has one file per tool.

Use `chk::command <name>` for every command-existence check in this repo. Don't use `$+commands[...]`, `command -v`, `which` or `type` directly.

Anything defined in `zsh.d` doesn't exist in non-interactive shells or scripts.

Before adding or changing anything in `config/zsh.d/`, load the `zsh-config` skill (`.claude/skills/zsh-config/SKILL.md`). It covers file placement, helpers, style and how to test.

## Secrets / 1Password

- Tool tokens are exported from files under `$XDG_CONFIG_HOME/<tool>/` (e.g. `github.zsh`, `gitlab.zsh`, `forgejo.zsh`). Those files hold `op://` secret references, not secret values. As a result, `GH_TOKEN`, `GITLAB_TOKEN` and `FORGEJO_TOKEN` are `op://` strings in the shell.
- `config/zsh.d/claude.zsh` replaces `claude` with a function that launches it through `op run --no-masking --env-file=$XDG_CONFIG_HOME/claude/op.env` (linked from `config/claude/`). Constraints that aren't obvious from the code:
  - `--no-masking` is required. With masking on, `op run` pipes stdout and claude loses its terminal (tested: `stdout-notty`).
  - `op run` resolves every `op://` reference in the environment, not just the env file. The function therefore unsets all exported `op://` variables first, so the personal tokens never reach Claude. Only `config/claude/op.env` supplies values, and those are agent-scoped tokens.
- `SECURITY.md` and `TODO.md` track the ongoing move of keys into 1Password.
