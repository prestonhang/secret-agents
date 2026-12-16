# Claude Code status line

A four-line status line for Claude Code.

Every part showing: in a git worktree with all git states, a Python virtualenv, vim mode and a non-default output style:

```
Opus 5.5 | 41% (82k/200k) | my-app-feature/src | ⎇ my-app-feature · (feature *1 +1 ≡1 ↑2 ↓1) +120 -30 | venv .venv
5h ████████████          60% resets in 2h30m  (Wed 2:11AM)  · limit in ~1h40m at this pace
7d ██████████▎  │        51% resets in 2d4h   (Fri 4:28AM)  · ~74% by reset
⏱ 1h12m @11:41PM · $1.23 ($1.02/h) · effort high 💭 · style Explanatory [I] · v2.1.345
```

Most sessions are shorter, since empty parts disappear:

```
Opus 5.5 | 29% (290k/1M) | Projects/secret-agents (main ↑2) +96 -1
5h ██       │            10% resets in 2h44m  (Wed 2:00AM)  · ~22% by reset
7d ▎            │         1% resets in 2d5h   (Fri 5:00AM)  · ~1% by reset
⏱ 1h9m @11:15PM · $3.37 ($2.93/h) · effort medium 💭 · v2.1.345
```

## What it shows

**Line 1**
- **Model**, colored by family: Opus magenta, Sonnet cyan, Haiku green, others blue. Suffixes like `(1M context)` are dropped, since the context size shows it.
- **Context usage** as `NN% (Xk/Nk)`, with large windows shown as `1M`. The percent is colored by how close it is to auto-compact: green, then yellow within 20 points, orange within 10, and red within 5 or compacting. Claude Code doesn't send the compact point, so the script estimates it as the window minus `COMPACT_BUFFER_TOKENS` (45k, about 77% of a 200k window). Check the buffer in `/context` and adjust if needed; `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` is used instead when set.
- **Location**: the path from the folder the session started in down to the current folder, like `Projects/secret-agents/.claude`. Outside that folder, the last two folders of the current directory (`~` for home), plus `⌂ project` in orange.
- **Worktree**: `⎇ name` before the git info when in a git worktree.
- **Git**: `(branch *changed +staged ≡stashes ↑ahead ↓behind)`: branch in yellow, `*N` changed or untracked files in red, `+N` staged files in green, `≡N` stashes in cyan, `↑N` commits ahead of the upstream in blue and `↓N` behind in red. Only nonzero counts show. Then the lines changed this session (`+added -removed`, hidden until something changes).
- **Environment**, at the end: `venv name` for an active Python virtualenv, and `⬢vX` for the Node version when the folder has a `package.json`.

**Lines 2–3**
- Bars for the 5-hour and 7-day usage limits on a gray track: green below 70%, yellow from 70%, orange from 80%, red from 90%. They fill in eighths of a cell, so they move about every 0.6%.
- A light `│` marks how far through the window you are. If the fill is past it, you're using the limit faster than time is passing.
- Each bar shows a countdown to the reset and the reset clock time.
- A projection of usage at reset if the current rate holds (`~74% by reset`), or in red, `limit in ~X at this pace` if you'd run out first.
- Until Claude Code sends usage-limit data (normally after the first reply), the bars show empty with `waiting for usage data`, so the status line keeps the same height.

**Line 4**
- **Session**: elapsed time and `@time` the line was last drawn (it only redraws after activity), cost with the burn rate per hour (after the first 5 minutes), effort level with 💭 when extended thinking is on, output style (hidden when default), the vim mode (`[N]`/`[I]`), and the Claude Code version.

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

## Testing

The live status line runs straight from this repo, so a broken edit breaks it right away. Check changes first:

```sh
.claude/statusline/test.sh      # PASS/FAIL per sample input, with run time
.claude/statusline/test.sh -v   # also print each rendered status line
```

It runs the script on each `test/fixtures/*.json` and checks it exits cleanly, prints nothing to stderr, prints exactly 4 lines, and contains each line of the matching `.expect` file. In `.expect` files, `@RED@text` and `@GRN@text` must appear in that color, and `@NOT@text` must not appear.

In fixtures, `@REPO@` becomes the repo path, `resets_in` (seconds from now) becomes a real `resets_at`, and `"_env": {"VAR": "value"}` sets environment variables for that run. `VIRTUAL_ENV` and `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` from your own shell are cleared, so they can't change results.

## Speed

About 13 ms per refresh inside a git repo and 6 ms outside one. Each refresh starts just two processes: `jq`, which reads Claude Code's data and does all the math and date formatting, and `git status` when in a repo. Everything else is plain bash. When editing, avoid adding `$(command)` calls or helpers like `awk`, `date` and `basename`; each costs about 1 ms. In a very large repo, `git status` is the slow part.

## Customizing

Everything you'd tweak is in the **Settings** block at the top of the script.

**Layout.** `LINES` has one entry per output line. `|` separates groups, parts in a group are joined by a space, and a `,` before a part joins it with ` · ` instead. Empty parts disappear along with their separator. For example, to show only the folder and git state, then the model and version, then only the 7-day bar:

```sh
LINES=(
  "dir git | model , version"
  "limit_7d"
)
```

Available parts: `model`, `context`, `dir`, `project`, `worktree`, `venv`, `node`, `git`, `lines`, `time`, `cost`, `effort`, `style`, `vim`, `version`, `limit_5h`, `limit_7d`. To add your own, write a `part_<name>` function that sets `$P` (leave it empty to hide the part) and add `<name>` to `LINES`.

**Other settings:**
- `COMPACT_BUFFER_TOKENS`: the estimated auto-compact reserve (compare with `/context`).
- `USAGE_CUTOFFS` and `CONTEXT_ROOM_CUTOFFS`: where colors turn yellow, orange and red.
- `BAR_WIDTH`, `BURN_AFTER_SECS`, the `ICON_*` symbols, and the colors. The below-70% green is 256-color code `71`; try `77` for brighter or `65` for subtler.
