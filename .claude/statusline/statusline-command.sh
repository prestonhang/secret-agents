#!/bin/bash
# Claude Code status line
# Speed: runs 2 processes per refresh (jq, and git status inside a repo). jq does all the math
# and date formatting; everything else is bash builtins. Keep it that way: each extra
# $(command) costs about 1 ms.

# Defaults in case the input is missing or malformed
model="?" fam="" ctx_pi=0 ctx_size=0 ctx_tok="" cwd="" proj_dir="" dur_s=0 cost_s="0.00" burn=""
add=0 del=0 wt="" eff="" think="" ver="" os_name="" vim="" clock=""
now=0 rl5_pi="" rl5_e=0 rl5_reset="" rl5_clk="" rl7_pi="" rl7_e=0 rl7_reset="" rl7_clk=""

# Read every field, and do all math and date formatting, in one jq pass
eval "$(jq -r '
  def s: tostring | @sh;
  def num: (if type == "number" then . else (tonumber? // 0) end);
  def money: (. * 100 | round) as $c | "\($c / 100 | floor).\($c % 100 | tostring | if length < 2 then "0" + . else . end)";
  def tok: if . >= 1000000 then (. / 1000000) as $m
             | if $m == ($m | floor) then "\($m | floor)M" else "\($m * 10 | round / 10)M" end
           else "\(. / 1000 | floor)k" end;
  def eighths: if . == null then 0 else (num * 160 / 100 + 0.5 | floor) as $e
             | if $e > 160 then 160 elif num > 0 and $e < 1 then 1 else $e end end;
  def clk: if . == null then "" else strflocaltime("%a %-I:%M%p") end;
  (now | floor) as $now
  | (.context_window.used_percentage // 0 | num) as $pct
  | (.context_window.context_window_size // 0 | num | floor) as $size
  | (.cost.total_duration_ms // 0 | num / 1000 | floor) as $dur
  | (.cost.total_cost_usd // 0 | num) as $cost
  | .rate_limits.five_hour as $r5 | .rate_limits.seven_day as $r7
  | "model=\(.model.display_name // "?" | s)",
    "fam=\("\(.model.id // "") \(.model.display_name // "")" | ascii_downcase | s)",
    "ctx_pi=\($pct | round)",
    "ctx_size=\($size)",
    "ctx_tok=\(if $size > 0 then "\($pct * $size / 100 | floor | tok)/\($size | tok)" else "" end | s)",
    "cwd=\(.workspace.current_dir // .cwd // "" | s)",
    "proj_dir=\(.workspace.project_dir // "" | s)",
    "dur_s=\($dur)",
    "cost_s=\($cost | money | s)",
    "burn=\(if $dur >= 300 then ($cost * 3600 / $dur | money) else "" end | s)",
    "add=\(.cost.total_lines_added // 0 | s)",
    "del=\(.cost.total_lines_removed // 0 | s)",
    "wt=\(.worktree.name // .workspace.git_worktree // "" | s)",
    "eff=\(.effort.level // "" | s)",
    "think=\(.thinking.enabled // "" | s)",
    "ver=\(.version // "" | s)",
    "os_name=\(.output_style.name // "" | s)",
    "vim=\(.vim.mode // "" | s)",
    "now=\($now)",
    "clock=\($now | strflocaltime("%-I:%M%p") | s)",
    "rl5_pi=\($r5.used_percentage | if . == null then "" else num | round end)",
    "rl5_e=\($r5.used_percentage | eighths)",
    "rl5_reset=\($r5.resets_at // "" | s)",
    "rl5_clk=\($r5.resets_at | clk | s)",
    "rl7_pi=\($r7.used_percentage | if . == null then "" else num | round end)",
    "rl7_e=\($r7.used_percentage | eighths)",
    "rl7_reset=\($r7.resets_at // "" | s)",
    "rl7_clk=\($r7.resets_at | clk | s)"
' 2>/dev/null)"
[ -z "$clock" ] && clock=$(date '+%-I:%M%p')  # only when the input could not be read

RST=$'\033[0m'; DIM=$'\033[2m'
RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; ORG=$'\033[38;5;208m'
MAG=$'\033[35m'; CYN=$'\033[36m'; BLU=$'\033[34m'; FGRN=$'\033[38;5;71m'
SEP=" ${DIM}|${RST} "; DOT=" ${DIM}·${RST} "
TRACK=$'\033[48;5;237m'              # bar track: gray background behind the fill
MARK=$'\033[38;5;252;48;5;237m'      # time marker on the empty track
MARKFILL=$'\033[38;5;252m'           # time marker inside the fill

# Helpers set a variable instead of printing, so callers avoid a $(subshell)
pct_color() { # pct -> $color (green <70, yellow >=70, orange >=80, red >=90)
  if   [ "$1" -ge 90 ]; then color=$RED
  elif [ "$1" -ge 80 ]; then color=$ORG
  elif [ "$1" -ge 70 ]; then color=$YEL
  else color=$FGRN; fi
}
dur_fmt() { # secs -> $dur (2d3h / 1h40m / 12m)
  local t=$1
  if   [ "$t" -ge 86400 ]; then dur="$((t/86400))d$(((t%86400)/3600))h"
  elif [ "$t" -ge 3600 ];  then dur="$((t/3600))h$(((t%3600)/60))m"
  else dur="$((t/60))m"; fi
}

# Model, colored by family
case "$fam" in
  *opus*)   mc=$MAG ;;
  *sonnet*) mc=$CYN ;;
  *haiku*)  mc=$GRN ;;
  *)        mc=$BLU ;;
esac
model=${model% (*}  # drop suffixes like "(1M context)"; the context size already shows it
out="${mc}${model}${RST}"

# Context usage, colored by distance to auto-compact (red = compacting or about to).
# Claude Code doesn't send the compact point, so it's estimated: the window minus a
# reserved buffer (check yours with /context). CLAUDE_AUTOCOMPACT_PCT_OVERRIDE wins if set.
COMPACT_BUFFER_TOKENS=45000
if [ -n "$CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" ]; then
  compact_at=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE%.*}
elif [ "$ctx_size" -gt "$COMPACT_BUFFER_TOKENS" ]; then
  compact_at=$(( 100 - COMPACT_BUFFER_TOKENS * 100 / ctx_size ))
else
  compact_at=80
fi
room=$(( compact_at - ctx_pi ))  # percentage points left before compacting
if   [ $room -le 5 ];  then cc=$RED
elif [ $room -le 10 ]; then cc=$ORG
elif [ $room -le 20 ]; then cc=$YEL
else cc=$FGRN; fi
ctx="${cc}${ctx_pi}%${RST}"
[ -n "$ctx_tok" ] && ctx="$ctx ${DIM}(${ctx_tok})${RST}"
out="$out$SEP$ctx"

# Directory: last two components, ~ for home
case "$cwd" in
  "$HOME") d="~" ;;
  "$HOME"/*) rel=${cwd#"$HOME"/}; case "$rel" in */*) d="${rel%/*}"; d="${d##*/}/${rel##*/}" ;; *) d="~/$rel" ;; esac ;;
  *) p=${cwd%/}; parent=${p%/*}; parent=${parent##*/}
     if [ -n "$parent" ]; then d="$parent/${p##*/}"; else d="/${p##*/}"; fi ;;
esac
loc="${BLU}${d}${RST}"

# Project folder, shown only when Claude is working outside it
if [ -n "$proj_dir" ] && [ -n "$cwd" ] && [ "$cwd" != "$proj_dir" ] && [ "${cwd#"$proj_dir"/}" = "$cwd" ]; then
  loc="$loc ${ORG}⌂ ${proj_dir##*/}${RST}"
fi

# Git: find the repo root by walking up (no process), then one status call
top=""; dir=$cwd
while [ -n "$dir" ]; do
  [ -e "$dir/.git" ] && { top=$dir; break; }
  dir=${dir%/*}
done
if [ -n "$top" ]; then
  # A linked worktree has a .git file pointing into the main repo's .git/worktrees/
  if [ -z "$wt" ] && [ -f "$top/.git" ]; then
    read -r gitfile < "$top/.git"
    case "$gitfile" in *"/worktrees/"*) wt=${top##*/} ;; esac
  fi
  br="" oid="" ahead=0 behind=0 stash=0 staged=0 changed=0
  while IFS= read -r l; do
    case "$l" in
      "# branch.oid "*)  oid=${l:13:7} ;;
      "# branch.head "*) br=${l#\# branch.head } ;;
      "# branch.ab "*)   read -r _ _ a b <<<"$l"; ahead=${a#+}; behind=${b#-} ;;
      "# stash "*)       stash=${l#\# stash } ;;
      [12]" "*)          [ "${l:2:1}" != . ] && staged=$((staged+1))
                         [ "${l:3:1}" != . ] && changed=$((changed+1)) ;;
      "u "*|"? "*)       changed=$((changed+1)) ;;
    esac
  done < <(git --no-optional-locks -C "$cwd" status --porcelain=v2 --branch --show-stash 2>/dev/null)
  if [ -n "$br" ]; then
    [ "$br" = "(detached)" ] && br=$oid
    g="${YEL}${br}${RST}"
    [ "$changed" -gt 0 ] && g="$g${RED}*${changed}${RST}"
    [ "$staged" -gt 0 ]  && g="$g ${GRN}+${staged}${RST}"
    [ "$stash" -gt 0 ]   && g="$g ${CYN}≡${stash}${RST}"
    [ "$ahead" -gt 0 ]   && g="$g ${GRN}↑${ahead}${RST}"
    [ "$behind" -gt 0 ]  && g="$g ${RED}↓${behind}${RST}"
    loc="$loc ${DIM}(${RST}${g}${DIM})${RST}"
  fi
fi

# Python venv / Node version (node only runs in folders with a package.json)
[ -n "$VIRTUAL_ENV" ] && loc="$loc ${CYN}🐍${VIRTUAL_ENV##*/}${RST}"
if [ -f "$cwd/package.json" ] && command -v node >/dev/null; then
  loc="$loc ${GRN}⬢$(node -v 2>/dev/null)${RST}"
fi

# Lines changed (hidden until something changes)
if [ "$add" != 0 ] || [ "$del" != 0 ]; then
  loc="$loc ${GRN}+${add}${RST} ${RED}-${del}${RST}"
fi

# Worktree
[ -n "$wt" ] && loc="$loc ${MAG}⎇ ${wt}${RST}"
out="$out$SEP$loc"

# Session: time, cost, burn rate (after 5 min, when it has settled), effort (💭 = extended thinking on), style, vim, version
# "@time" = when these numbers were drawn; the line only redraws after activity
dur_fmt "$dur_s"
tail="${DIM}⏱ ${dur}${clock:+ @$clock}${RST} \$${cost_s}"
[ -n "$burn" ] && tail="$tail ${DIM}(\$${burn}/h)${RST}"
if [ -n "$eff" ]; then
  tail="$tail${DOT}${DIM}effort${RST} $eff"
  [ "$think" = true ] && tail="$tail 💭"
elif [ "$think" = true ]; then
  tail="$tail${DOT}💭"
fi
[ -n "$os_name" ] && [ "$os_name" != "default" ] && tail="$tail${DOT}${DIM}style${RST} ${os_name}"
case "$vim" in NORMAL) tail="$tail ${BLU}[N]${RST}" ;; INSERT) tail="$tail ${GRN}[I]${RST}" ;; esac
[ -n "$ver" ] && tail="$tail${DOT}${DIM}v${ver}${RST}"
out="$out$SEP$tail"

printf '%s\n' "$out"

# Progress bars
PARTS=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")
bar() { # label pct eighths resets_at reset_clock window_secs
  local label=$1 pi=$2 eighths=$3 rs=$4 rclk=$5 win=$6
  # No data yet (normally until the first reply): draw an empty bar so the height stays fixed
  if [ -z "$pi" ]; then
    printf '%s %s%20s%s %s --%%%s %swaiting for usage data%s\n' "$label" "$TRACK" "" "$RST" "$DIM" "$RST" "$DIM" "$RST"
    return
  fi
  pct_color "$pi"; local c=$color
  local w=20 full=$((eighths/8)) part=$((eighths%8))

  # Time marker: where "now" sits in the window. Fill past it = using faster than time passes
  local mark=-1 elapsed=0 left=0
  if [ -n "$rs" ]; then
    left=$((rs - now)); elapsed=$((win - left))
    [ "$elapsed" -gt 0 ] && [ "$left" -gt 0 ] && mark=$((elapsed * w / win))
  fi

  local b="" i
  for ((i=0;i<w;i++)); do
    if   [ $i -lt $full ]; then
      if [ $i -eq $mark ]; then b+="${MARKFILL}█${RST}${c}${TRACK}"; else b+="█"; fi
    elif [ $i -eq $full ] && [ $part -gt 0 ]; then b+="${PARTS[$part]}"
    elif [ $i -eq $mark ]; then b+="${MARK}│${RST}${c}${TRACK}"
    else b+=" "; fi
  done

  local r=""
  if [ -n "$rs" ] && [ "$left" -gt 0 ]; then
    # Fixed widths so the countdown, clock and projection line up across bars
    local cd clk
    dur_fmt "$left"
    printf -v cd '%-6s' "$dur"
    printf -v clk '%-14s' "($rclk)"
    r=" ${DIM}resets in ${cd} ${clk}${RST}"
  fi

  # Projection: usage at reset if the current rate holds
  # Skip the first 5% of the window, when there is too little data to project
  if [ "$pi" -ge 100 ]; then
    r="$r${RED}· limit reached${RST}"
  elif [ "$mark" -ge 0 ] && [ $((elapsed * 20)) -ge "$win" ] && [ "$pi" -gt 0 ]; then
    local proj=$(( pi * win / elapsed ))
    if [ $proj -ge 100 ]; then
      dur_fmt $(( (100-pi) * elapsed / pi ))
      r="$r${RED}· limit in ~${dur} at this pace${RST}"
    else
      pct_color "$proj"
      r="$r${color}· ~${proj}% by reset${RST}"
    fi
  fi
  printf '%s %s%s%s %s%3s%%%s%s\n' "$label" "$c$TRACK" "$b" "$RST" "$c" "$pi" "$RST" "$r"
}
bar "5h" "$rl5_pi" "$rl5_e" "$rl5_reset" "$rl5_clk" 18000
bar "7d" "$rl7_pi" "$rl7_e" "$rl7_reset" "$rl7_clk" 604800
