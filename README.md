# secret-agents

This is where my agentic workflow setup and discoveries go: configs, scripts, prompts, and notes on what works (and what doesn't) when working with AI coding agents like Claude Code.

## Contents

| Path | What's in it |
| --- | --- |
| [`.claude/install.sh`](.claude/install.sh) | Links everything below into `~/.claude`, so this repo is the source of truth |
| [`.claude/user/settings.json`](.claude/user/settings.json) | Global Claude Code settings: plugins, theme, status line |
| [`.claude/user/CLAUDE.md`](.claude/user/CLAUDE.md) | Global instructions Claude follows in every session |
| [`.claude/statusline/`](.claude/statusline/) | A custom Claude Code status line covering model, context, git, cost and usage limits |

## Install

```sh
.claude/install.sh           # link everything into ~/.claude (existing files are backed up first)
.claude/install.sh --check   # report which links are in place; changes nothing
```

Backups go to `~/.claude/secret-agents-backups/<date>/`.

Some Claude Code commands, like `/config` or `/plugin`, write to `settings.json`. If one replaces the link with a regular file, `--check` reports it. Copy any new settings into `.claude/user/settings.json`, then run the install again.

## Notifications

No setup needed in Ghostty: Claude Code sends desktop notifications natively when it finishes a task or waits for a permission prompt while you're away from the terminal. Allow Ghostty in System Settings → Notifications. For other terminals, see [Claude Code's terminal docs](https://code.claude.com/docs/en/terminal-config).

## Conventions

- Anything specific to Claude Code lives under `.claude/`. Setups that work with any tool go at the top level.
- Files that belong in `~/.claude` go in `.claude/user/`, not directly in `.claude/`: Claude Code reads a repo's own `.claude/settings.json` and `.claude/CLAUDE.md` as settings for that project, so they'd load twice here.
- Each setup gets its own folder with a `README.md` explaining what it does and how to install it.
- Discoveries and notes go next to the setup they relate to, or in `notes/` if they stand alone.
