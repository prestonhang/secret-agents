# Claude Code status line

A three-line status line for Claude Code.

```
Opus 5.5 | 41% (82k/200k) | Projects/repo (main*3 +1 ≡1) ↑2 🐍.venv +120 -30 | ⏱ 1h12m $1.23 ($1.02/h) · effort: high · v2.4.1 · style: Explanatory [I]
5h ████████████░░░░░░░░  60% resets 12:15AM · ~1h40m left at current pace
7d ██████████████████░░  91% resets Sat 9:05AM
```

## What it shows

**Line 1**
- **Model**, colored by family: Opus magenta, Sonnet cyan, Haiku green, others blue.
- **Context usage** as `NN% (Xk/Nk)`. Usage percents use one color scale: green below 70%, yellow from 70%, orange from 80%, red from 90%.
- **Location**: the last two folders of the current directory, then the git branch with:
  - `*N` changed or untracked files, `+N` staged files, `≡N` stashes
  - `↑N` commits ahead and `↓N` commits behind the upstream branch
- **Environment**: `🐍name` for an active Python virtualenv, and `⬢vX` for the Node version when the folder has a `package.json`.
- **Lines changed** in the session (`+added -removed`), and `⎇ wt:name` when in a worktree.
- **Session**: elapsed time, cost, burn rate per hour (after the first minute), effort level, Claude Code version, output style (hidden when default), and the vim mode (`[N]`/`[I]`).

**Lines 2–3**
- 20-character bars for the 5-hour and 7-day usage limits, each with a reset time and the same color scale.
- The 5-hour bar adds a pace estimate: red `~X left at current pace` if you'd hit the limit before it resets, otherwise a dim `on pace`.
- These bars only appear once Claude Code sends usage-limit data, normally after the first reply.

## Install

Requires `jq` and `git`.

```sh
cp .claude/statusline/statusline-command.sh ~/.claude/statusline-command.sh
```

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
