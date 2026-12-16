# Claude Code status line

A three-line status line for Claude Code.

```
Opus 5.5 | 41% (82k/200k) | Projects/repo (main*3 +1 ≡1 ↑2) 🐍.venv +120 -30 | ⏱ 1h12m @10:42PM $1.23 ($1.02/h) · effort high · style Explanatory [I]
5h ████████████          60% resets in 2h30m  (Wed 12:36AM) · limit in ~1h40m at this pace
7d ██████████▎  │        51% resets in 2d4h   (Thu 1:52AM)  · ~74% by reset
Claude Code v2.1.345
```

## What it shows

**Line 1**
- **Model**, colored by family: Opus magenta, Sonnet cyan, Haiku green, others blue.
- **Context usage** as `NN% (Xk/Nk)`, with large windows shown as `1M`. The percent is colored by how close it is to auto-compact: green, then yellow within 20 points, orange within 10, and red within 5 or compacting. Claude Code doesn't send the compact point, so the script estimates it as the window minus `COMPACT_BUFFER_TOKENS` (45k, about 77% of a 200k window). Check the buffer in `/context` and adjust if needed; `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` is used instead when set.
- **Location**: the last two folders of the current directory (`~` for home). If Claude is working outside the project folder, `⌂ project` shows in orange. Then the git branch with:
  - `*N` changed or untracked files, `+N` staged files, `≡N` stashes
  - `↑N` commits ahead and `↓N` commits behind the upstream branch
- **Environment**: `🐍name` for an active Python virtualenv, and `⬢vX` for the Node version when the folder has a `package.json`.
- **Lines changed** in the session (`+added -removed`, hidden until something changes), and `⎇ name` when in a git worktree.
- **Session**: elapsed time, `@time` the line was last drawn (it only redraws after activity), cost, burn rate per hour (after the first 5 minutes), effort level, output style (hidden when default), and the vim mode (`[N]`/`[I]`).

**Lines 2–3**
- Bars for the 5-hour and 7-day usage limits on a gray track: green below 70%, yellow from 70%, orange from 80%, red from 90%. They fill in eighths of a cell, so they move about every 0.6%.
- A light `│` marks how far through the window you are. If the fill is past it, you're using the limit faster than time is passing.
- Each bar shows a countdown to the reset and the reset clock time.
- A projection of usage at reset if the current rate holds (`~74% by reset`), or in red, `limit in ~X at this pace` if you'd run out first.
- These bars only appear once Claude Code sends usage-limit data, normally after the first reply.
- The Claude Code version goes on the last line.

## Install

Requires `jq` and `git`.

Link the script from this repo, so the repo stays the source of truth and edits take effect on the next refresh:

```sh
ln -sf "$PWD/.claude/statusline/statusline-command.sh" ~/.claude/statusline-command.sh
```

Run it from the repo root. To use a fixed copy instead, `cp` the file rather than linking it.

Then add this to `~/.claude/settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "bash ~/.claude/statusline-command.sh"
}
```

## Customizing

- Colors are defined near the top of the script. The below-70% green is 256-color code `71`; try `77` for brighter or `65` for subtler.
- Test changes without restarting Claude Code by piping sample JSON in:

```sh
echo '{"model":{"display_name":"Opus 5.5"},"workspace":{"current_dir":"'"$PWD"'"},"context_window":{"used_percentage":75,"context_window_size":200000,"total_input_tokens":150000}}' \
  | bash .claude/statusline/statusline-command.sh
```
