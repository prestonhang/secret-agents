# secret-agents

This is where my agentic workflow setup and discoveries go: configs, scripts, prompts, and notes on what works (and what doesn't) when working with AI coding agents like Claude Code.

## Contents

| Path | What's in it |
| --- | --- |
| [`claude/install.sh`](claude/install.sh) | Links everything below into `~/.claude`, so this repo is the source of truth |
| [`claude/user/settings.json`](claude/user/settings.json) | Global Claude Code settings: plugins, theme, and status line |
| [`claude/user/CLAUDE.md`](claude/user/CLAUDE.md) | Global instructions Claude follows in every session |
| [`claude/statusline/`](claude/statusline/) | A custom Claude Code status line covering model, context, git, cost and usage limits |

## Install

```sh
claude/install.sh           # link everything into ~/.claude (existing files are backed up first)
claude/install.sh --check   # report which links are in place; changes nothing
```

Backups go to `~/.claude/secret-agents-backups/<date>/`.

Some Claude Code commands, like `/config` or `/plugin`, write to `settings.json`. If one replaces the link with a regular file, `--check` reports it. Copy any new settings into `claude/user/settings.json`, then run the install again.

## Conventions

- Anything specific to Claude Code lives under `claude/`. Setups that work with any tool go at the top level.
- The folder is `claude/`, not `.claude/`: Claude Code would read a repo's own `.claude/settings.json` and `.claude/CLAUDE.md` as settings for this project, so the global files would load twice.
- Files that are linked into `~/.claude` go in `claude/user/`.
- Each setup gets its own folder with a `README.md` explaining what it does and how to install it.
- Discoveries and notes go next to the setup they relate to.
