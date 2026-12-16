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

Parts are listed left to right, in the order they appear in the full example above. `|` separates groups and `·` separates parts within a group. A part with nothing to show disappears along with its separator.

### Line 1: what's running and where

```
Opus 5.5 | 41% (82k/200k) | my-app-feature/src | ⎇ my-app-feature · (feature *1 +1 ≡1 ↑2 ↓1) +120 -30 | venv .venv
```

| Part | Example | What it means |
|---|---|---|
| Model | `Opus 5.5` | Current model, colored by family: Opus magenta, Sonnet cyan, Haiku green, others blue. Suffixes like `(1M context)` are dropped, since the context size shows it. |
| Context | `41% (82k/200k)` | Context used, then tokens used out of the window (`1M` for large windows). The percent is colored by how close it is to auto-compact: green, then yellow within 20 points, orange within 10, red within 5 or compacting. See the note below. |
| Folder | `my-app-feature/src` | Path from the folder the session started in down to the current folder. If Claude is working outside the starting folder, it shows the last two folders (`~` for home) plus an orange `⌂ project`. |
| Worktree | `⎇ my-app-feature` | Shown only in a linked git worktree. |
| Git | `(feature *1 +1 ≡1 ↑2 ↓1)` | Branch (yellow), then only the nonzero counts: `*` changed or untracked files (red), `+` staged files (green), `≡` stashes (cyan), `↑` commits ahead of the upstream (blue), `↓` commits behind (red). Hidden outside git. |
| Lines changed | `+120 -30` | Lines added and removed this session. Hidden until something changes. |
| Environment | `venv .venv` | Active Python virtualenv, and `⬢vX` for the Node version when the folder has a `package.json`. |

**About the compact estimate:** Claude Code doesn't send the auto-compact point, so the script estimates it as the window minus `COMPACT_BUFFER_TOKENS` (45k, about 77% of a 200k window). Compare it with the buffer `/context` shows and adjust if needed. A numeric `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` is used instead when set.

### Lines 2–3: usage limits

```
5h ████████████          60% resets in 2h30m  (Wed 2:11AM)  · limit in ~1h40m at this pace
7d ██████████▎  │        51% resets in 2d4h   (Fri 4:28AM)  · ~74% by reset
```

| Part | Example | What it means |
|---|---|---|
| Label | `5h`, `7d` | The 5-hour and 7-day usage limits. |
| Bar | `██████████▎  │` | Usage on a gray track, filling in eighths of a cell (about every 0.6%). The light `│` marks how far through the window you are; fill past it means you're using the limit faster than time is passing. |
| Percent | `51%` | Usage so far. The bar and percent are green below 70%, yellow from 70%, orange from 80%, red from 90%. |
| Countdown | `resets in 2d4h` | Time until the limit resets. |
| Reset time | `(Fri 4:28AM)` | When it resets. |
| Projection | `~74% by reset` | Usage at reset if the current rate holds, colored like the percent. In red, `limit in ~X at this pace` if you'd run out first, or `limit reached`. Hidden for the first 5% of the window. |

Columns line up between the two bars. Until Claude Code sends usage data (normally after the first reply), each bar shows empty with `--% waiting for usage data`, so the height stays fixed.

### Line 4: session

```
⏱ 1h12m @11:41PM · $1.23 ($1.02/h) · effort high 💭 · style Explanatory [I] · v2.1.345
```

| Part | Example | What it means |
|---|---|---|
| Time | `⏱ 1h12m @11:41PM` | Session length, then when the status line was last drawn. It only redraws after activity, so an old time means the numbers are stale. |
| Cost | `$1.23 ($1.02/h)` | Session cost, then the burn rate per hour (shown after the first 5 minutes). |
| Effort | `effort high 💭` | Effort level; 💭 means extended thinking is on. |
| Style and vim | `style Explanatory [I]` | Output style (hidden when default), then the vim mode: `[N]` normal, `[I]` insert (hidden when vim mode is off). |
| Version | `v2.1.345` | Claude Code version. |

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
