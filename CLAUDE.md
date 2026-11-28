# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is a dotfiles repository managed with [Chezmoi](https://www.chezmoi.io/). Chezmoi handles all installation and synchronization of configuration files to their target locations.

## Chezmoi Commands

```bash
chezmoi apply          # Apply changes from source to home directory
chezmoi diff           # Preview what changes would be applied
chezmoi edit <file>    # Edit a managed file (opens in editor)
chezmoi add <file>     # Add a new file to chezmoi management
chezmoi re-add         # Re-add modified files
chezmoi cd             # Change to chezmoi source directory
```

## File Naming Conventions

Chezmoi uses special prefixes in the source directory:
- `dot_` → `.` (e.g., `dot_zshrc` becomes `.zshrc`)
- `create_` → Only create if file doesn't exist (used for local-only config)
- `.tmpl` suffix → Template file processed with Go templates

## Architecture

### Template System
Files ending in `.tmpl` are processed with Go templates. Key template variables:
- `.chezmoi.os` - Operating system (darwin, linux, windows)
- `.chezmoi.osRelease` - Linux distro info (`id`, `idLike`). On macOS the key
  exists but holds an empty map, so it is falsy rather than missing.
  Read it with `dig "id" "" .chezmoi.osRelease` — chezmoi runs templates with
  `missingkey=error`, so a plain `.chezmoi.osRelease.idLike` fails hard on any
  distro that omits `ID_LIKE`. `dig` covers both that and the empty macOS map.

### Shell Config Layout
Split by which shells zsh sources each file for:
- `dot_zshenv.tmpl` - every zsh, including non-interactive. `PATH`, `EDITOR`,
  `LANG`, `GOPATH`, Homebrew. Sources `~/.zshenv.local` last, then re-applies
  `$my_path` so directories the local file added to it outrank the system ones.
- `dot_zprofile` - login shells. Re-prepends `$my_path` to undo macOS
  `path_helper` reordering. Skipped off macOS via `.chezmoiignore`.
- `dot_zshrc.tmpl` - interactive shells. Oh My Zsh, prompt, aliases, completions.
  Plugin list is gated per platform.

### Machine Config
Three places for a setting, in the order `.zshrc` reaches them:

| Where | Tracked? | For |
| --- | --- | --- |
| inline in `dot_zshrc.tmpl`, behind `eq .chezmoi.os` | yes | per-OS settings |
| `~/.config/zsh/hosts/<host>.zsh` | yes | one machine, worth syncing |
| `~/.zshrc.local` | no | one machine, must stay off GitHub |

The last two load after the aliases, so both can override what `.zshrc` itself
defines. Nothing loads before Oh My Zsh any more — settings OMZ reads as it
loads (`plugins`, `ZSH_THEME`, `zstyle`) are set in the template, which is the
only thing that runs early enough.

The table covers interactive shells. Environment that `ssh host cmd`, scripts
and editors need goes in the untracked `~/.zshenv.local` instead. Its `PATH`
additions go in `my_path`, never `path` directly, or macOS `path_helper`
demotes them in login shells.

`<host>` is baked in at apply time: `LocalHostName` on macOS, `.chezmoi.hostname`
elsewhere. Not `hostname` — that follows DHCP and drifts between names on one
machine. Renaming a machine means renaming its `hosts/` file and re-applying;
nothing warns when a host file stops matching, it just stops being sourced.

### Personal Switch
`.chezmoi.toml.tmpl` asks one question at `chezmoi init`, including the
bootstrap's `chezmoi init --apply pcodes`: `personal`, a bool stored in the
untracked `~/.config/chezmoi/chezmoi.toml`. True on the MacBook Air and the
CachyOS box, false on the work Mac and the work Linux devserver. It gates the
Claude Code config (below), the other personal-only paths under Conditional
Ignore, and Neovim's base LazyVim extras.

The key is absent from a config that `chezmoi init` has not regenerated from
this template, and `missingkey=error` makes a bare `.personal` fail there. Read
it with `dig "personal" false .`, or guard with `hasKey . "personal"` when absent
and false must differ.

To answer without a prompt, `--promptBool` takes the prompt text, not the key:
`chezmoi init --promptBool 'Personal machine (gets Claude Code config)=true'`.

`chezmoi init` rewrites the whole config file from the template. Any other
per-machine chezmoi setting must live in `.chezmoi.toml.tmpl`, or the next init
drops it.

### Local Customization Pattern
`create_` files are created once and never overwritten, so machine-local edits
survive `chezmoi apply`:
- `create_dot_zshenv.local` - environment for every zsh, sourced last by `.zshenv`
- `create_dot_zshrc.local`
- `dot_config/exact_kitty/create_local.conf` - kitty local settings, included last
- `dot_config/exact_wezterm/create_local.lua` - Wezterm local settings module
- `dot_config/nvim/lua/plugins/create_local.lua` - Neovim local plugins, and
  option overrides: its top-level code runs after `config/options.lua`
- `create_dot_tmux.conf.local` - sourced by `.tmux.conf` before TPM, so its
  `@plugin` lines install too

Neovim's base LazyVim extras are imported in `lua/exact_config/lazy.lua.tmpl`,
on personal machines only, after `lazyvim.plugins` and before `plugins`
(LazyVim warns on any other order). `lazyvim.json` is untracked and holds each
machine's own extras; on a work machine those are all of them.

### Git config
`dot_config/git/config.tmpl` targets `~/.config/git/config`, leaving
`~/.gitconfig` to the work machines' own tooling; git reads it second, so it
wins. `.chezmoiremove` deletes `~/.gitconfig` on personal machines only, where
it is chezmoi's old copy. Drop that entry once both personal machines have
applied.

### Exact Directories
`exact_` directories delete anything in the target that isn't in the source, so
removing a file from this repo actually removes it from the machine: `exact_bat`,
`exact_kitty`, `exact_wezterm`, `exact_zsh`, `exact_hosts`, and `nvim/lua/exact_config`.

`exact_` applies per directory and does not descend, so a subdirectory that
should be exact needs the prefix too.

`.chezmoiignore` paths survive `exact_` cleanup. That is how a machine keeps
extra files in the terminal directories: kitty's `local-*.conf` and `ssh.conf`,
and WezTerm's `local-*.lua`, which `local.conf` / `local.lua` pull in. Any
other untracked file there is deleted, including ones kitty writes itself, like
`current-theme.conf`.

Verified: `exact_` does **not** touch files supplied by `.chezmoiexternal.toml`
(the bat theme survives), and does **not** touch `create_` files or their local
edits. `nvim/lua/plugins` is deliberately left inexact — plugin files get dropped
in there by hand.

Scoping a diff to a path hides `exact_` deletions: `chezmoi diff ~/.claude`
prints nothing while bare `chezmoi diff` prints the deletion (v2.72.0).
`chezmoi status` reports them as ` D` rows either way, so use status before
applying a change that adds or narrows an `exact_` directory.

### Claude Code config
`dot_claude` tracks four things: `CLAUDE.md`, `executable_statusline-command.sh.tmpl`,
the `empty_dot_i-have-adhd-always` flag, and `symlink_skills.tmpl`. It is **not** an `exact_` directory — the rest of `~/.claude`
is transcripts, history, caches and a 99 MB `plugins/` tree that chezmoi must
leave alone.

All four apply only where `personal` is true. `.chezmoiignore` skips `.claude`
otherwise. Where `personal` is false,
`.chezmoiscripts/run_once_after_remove-claude-config.sh.tmpl` deletes the four
targets by exact path. It runs **once** per machine, so Claude config written by
hand there afterwards is safe. `.chezmoiremove` would delete on every apply
instead. A new file under `dot_claude/` needs its own line in that script, or a
machine switched to false keeps its old copy. Never use a glob there: it would
reach Claude Code's own state.

`settings.json` is untracked on purpose. Claude Code rewrites it, and its
`autoMode` block caches per-project infrastructure detail that this repo is too
public for. The plugin and marketplace set is documented in README.md instead, as
a manual runbook. The `statusLine` key lives there too: the script is tracked but
nothing invokes it until that key exists, so a fresh machine gets the script and
no status line.

`executable_statusline-command.sh.tmpl` is a template only for its OS glyph,
which branches on `.chezmoi.os` and, on Linux, on `osRelease` for the Arch logo.
The glyph is empty on platforms with no branch, and the `printf` drops its
padding along with it.

`~/.claude/skills` is a symlink to `~/Code/claude-skills`, a separate private
repo (pcodes/claude-skills) that holds the skills that apply everywhere. chezmoi
does not clone it, so the symlink dangles until it is cloned by hand. Claude Code
writes its claude.ai-synced skills to `~/.claude/skills/synced/`, which lands in
that repo and is gitignored there. Project-specific skills belong in that
project's own `.claude/skills/`.

### External Dependencies
`.chezmoiexternal.toml` defines git repos and files fetched automatically:
- Oh My ZSH and plugins (zsh-syntax-highlighting, zsh-autosuggestions, autoupdate)
- Powerlevel10k theme
- Tokyo Night theme files for bat and kitty
- kitty's app icon, `kitty.app.png`

Every entry sets `refreshPeriod`; without it chezmoi re-fetches on every apply.
Every `git-repo` entry clones at depth 1 and pulls `--ff-only`, which keeps it
shallow.

### Scripts
Scripts live in `.chezmoiscripts/`, which runs them without also registering a
target path under `$HOME`.

`run_onchange_after_build-bat-cache.sh.tmpl` runs `bat cache --build`, which is
what makes the externally-fetched theme selectable. It re-runs when the hash of
`dot_config/exact_bat/config` embedded in it changes.

`run_once_after_remove-claude-config.sh.tmpl` renders empty unless `personal` is
false, and chezmoi skips empty scripts. See Claude Code config.

`run_once_after_remove-homelab-dadbod.sh.tmpl` is the same pattern for nvim's
homelab database config: `dadbod.lua` and the four `dbui_queries` files, by
exact path. `.chezmoiremove` can't do this one, because chezmoi skips removing
a path that `.chezmoiignore` also lists.

### Conditional Ignore
`.chezmoiignore` excludes repo docs (`README.md`, `CLAUDE.md`) from being applied to `$HOME`.
It also gates files by OS: `.zprofile` is macOS-only, and the kitty
`.desktop` override is Linux-only.
`.claude`, `.config/1Password`, nvim's `dadbod.lua` and `dbui_queries` are
skipped where `personal` is not true.

### 1Password SSH agent
`dot_config/1Password/ssh/agent.toml` lists the vaults the agent serves keys
from: Private and Homelab. Its presence replaces the agent's built-in default
(Private only), so removing the Private entry drops every personal key. A
listed vault that doesn't exist is skipped silently; a file that fails to parse
stops the agent, and 1Password reports why under Settings → Developer.

## Linters/Formatters

- Lua: LuaFormatter
- Bash: Shellcheck + Bashfmt
