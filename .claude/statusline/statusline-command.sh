#!/bin/bash
# Claude Code status line. Reads Claude Code's session JSON on stdin, prints one line per LINES entry.
# Speed: 2 processes per refresh (jq, plus git status inside a repo); everything else is
# bash builtins. Keep it that way: each extra $(command) costs about 1 ms.

# ============================== Settings ==============================

# Layout: one entry per line. "|" separates groups. Within a group, parts are joined by
# a space, or by " · " when a "," comes before the part. Empty parts disappear along with
# their separator. Each part is a part_<name> function below.
LINES=(
  "model | context | dir project | worktree venv node | branch , files , lines"
  "limit_5h"
  "limit_7d"
  "time , cost , effort , style vim , version"
)

COMPACT_BUFFER_TOKENS=45000   # estimated auto-compact reserve; compare with /context
USAGE_CUTOFFS="70 80 90"      # usage % where color turns yellow, orange, red
CONTEXT_ROOM_CUTOFFS="20 10 5" # points left before auto-compact where it turns yellow, orange, red
BAR_WIDTH=20                  # usage bar cells
BURN_AFTER_SECS=300           # show $/h only after this long, when it has settled
PROJECT_AFTER_PCT=5           # skip the usage projection until this % of the window has passed

ICON_TIME="⏱" ICON_THINK="💭" ICON_PROJECT="⌂" ICON_WORKTREE="⎇" ICON_VENV="🐍" ICON_NODE="⬢"

RST=$'\033[0m'; DIM=$'\033[2m'
RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; ORG=$'\033[38;5;208m'
MAG=$'\033[35m'; CYN=$'\033[36m'; BLU=$'\033[34m'; FGRN=$'\033[38;5;71m'
TRACK=$'\033[48;5;237m'              # bar track: gray background behind the fill
MARK=$'\033[38;5;252;48;5;237m'      # time marker on the empty track
MARKFILL=$'\033[38;5;252m'           # time marker inside the fill
SEP=" ${DIM}|${RST} "; DOT=" ${DIM}·${RST} "

# ============================== Input ==============================

# Defaults in case the input is missing or malformed
model="?" fam="" ctx_pi=0 ctx_size=0 ctx_tok="" cwd="" proj_dir="" dur_s=0 cost_s="0.00" burn=""
add=0 del=0 wt="" eff="" think="" ver="" os_name="" vim="" clock="" now=0
rl5_pi="" rl5_e=0 rl5_reset="" rl5_clk="" rl7_pi="" rl7_e=0 rl7_reset="" rl7_clk=""

# Read every field, and do all math and date formatting, in one jq pass
eval "$(jq -r --argjson w "$BAR_WIDTH" --argjson burn_after "$BURN_AFTER_SECS" '
  def s: tostring | @sh;
  def num: if type == "number" then . else (tostring | tonumber? // 0) end;
  def ts:  # epoch seconds, from a number or an ISO 8601 string; null if unreadable
    if type == "number" then floor
    elif type == "string" then (tonumber? // (sub("\\.[0-9]+"; "") | fromdateiso8601?) // null)
    else null end;
  def money: (. * 100 | round) as $c | "\($c / 100 | floor).\($c % 100 | tostring | if length < 2 then "0" + . else . end)";
  def tok: if . >= 1000000 then (. / 1000000) as $m
             | if $m == ($m | floor) then "\($m | floor)M" else "\($m * 10 | round / 10)M" end
           else "\(. / 1000 | floor)k" end;
  def limit($k):  # one usage limit -> <k>_pi, <k>_e (fill in eighths of a cell), <k>_reset, <k>_clk
    (.used_percentage | if . == null then null else num end) as $p
    | (.resets_at | ts) as $r
    | "\($k)_pi=\(if $p == null then "" else $p | round end)",
      "\($k)_e=\(if $p == null then 0 else ($p * $w * 8 / 100 + 0.5 | floor) as $e
                 | if $e > $w * 8 then $w * 8 elif $p > 0 and $e < 1 then 1 else $e end end)",
      "\($k)_reset=\($r // "")",
      "\($k)_clk=\(if $r == null then "" else $r | strflocaltime("%a %-I:%M%p") end | s)";
  (now | floor) as $now
  | (.context_window.used_percentage // 0 | num) as $pct
  | (.context_window.context_window_size // 0 | num | floor) as $size
  | (.cost.total_duration_ms // 0 | num / 1000 | floor) as $dur
  | (.cost.total_cost_usd // 0 | num) as $cost
  | "model=\(.model.display_name // "?" | s)",
    "fam=\("\(.model.id // "") \(.model.display_name // "")" | ascii_downcase | s)",
    "ctx_pi=\($pct | round)",
    "ctx_size=\($size)",
    "ctx_tok=\(if $size > 0 then "\($pct * $size / 100 | floor | tok)/\($size | tok)" else "" end | s)",
    "cwd=\(.workspace.current_dir // .cwd // "" | s)",
    "proj_dir=\(.workspace.project_dir // "" | s)",
    "dur_s=\($dur)",
    "cost_s=\($cost | money | s)",
    "burn=\(if $dur >= $burn_after then ($cost * 3600 / $dur | money) else "" end | s)",
    "add=\(.cost.total_lines_added // 0 | num | floor)",
    "del=\(.cost.total_lines_removed // 0 | num | floor)",
    "wt=\(.worktree.name // .workspace.git_worktree // "" | s)",
    "eff=\(.effort.level // "" | s)",
    "think=\(.thinking.enabled // "" | s)",
    "ver=\(.version // "" | s)",
    "os_name=\(.output_style.name // "" | s)",
    "vim=\(.vim.mode // "" | s)",
    "now=\($now)",
    "clock=\($now | strflocaltime("%-I:%M%p") | s)",
    (.rate_limits.five_hour // {} | limit("rl5")),
    (.rate_limits.seven_day // {} | limit("rl7"))
' 2>/dev/null)"
[ -z "$clock" ] && clock=$(date '+%-I:%M%p')  # only when the input could not be read

# ============================== Helpers ==============================
# Helpers set a variable instead of printing, so callers avoid a $(subshell).

color_at() { # value yellow_at orange_at red_at -> $color
  if   [ "$1" -ge "$4" ]; then color=$RED
  elif [ "$1" -ge "$3" ]; then color=$ORG
  elif [ "$1" -ge "$2" ]; then color=$YEL
  else color=$FGRN; fi
}
usage_color() { color_at "$1" $USAGE_CUTOFFS; }

dur_fmt() { # secs -> $dur (2d3h / 1h40m / 12m)
  local t=$1
  if   [ "$t" -ge 86400 ]; then dur="$((t/86400))d$(((t%86400)/3600))h"
  elif [ "$t" -ge 3600 ];  then dur="$((t/3600))h$(((t%3600)/60))m"
  else dur="$((t/60))m"; fi
}

find_repo() { # -> $repo_top (empty outside git) and $wt; walks up for .git, no process; runs once
  [ -n "$repo_checked" ] && return
  repo_checked=1 repo_top=""
  local dir=$cwd gitfile
  while [ -n "$dir" ]; do
    [ -e "$dir/.git" ] && { repo_top=$dir; break; }
    dir=${dir%/*}
  done
  # A linked worktree has a .git file pointing into the main repo's .git/worktrees/
  if [ -n "$repo_top" ] && [ -z "$wt" ] && [ -f "$repo_top/.git" ]; then
    read -r gitfile < "$repo_top/.git"
    case "$gitfile" in *"/worktrees/"*) wt=${repo_top##*/} ;; esac
  fi
}

# ============================== Parts ==============================
# Each part sets $P to its text, or leaves it empty to be skipped.

part_model() {
  local mc
  case "$fam" in
    *opus*)   mc=$MAG ;;
    *sonnet*) mc=$CYN ;;
    *haiku*)  mc=$GRN ;;
    *)        mc=$BLU ;;
  esac
  P="${mc}${model% (*}${RST}"  # drop suffixes like "(1M context)"; the context size shows it
}

# Context usage, colored by distance to auto-compact (red = compacting or about to).
# Claude Code doesn't send the compact point, so it's estimated: the window minus
# COMPACT_BUFFER_TOKENS. A numeric CLAUDE_AUTOCOMPACT_PCT_OVERRIDE wins if set.
part_context() {
  local compact_at=80 o=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE%.*}
  case "$o" in
    ''|*[!0-9]*) [ "$ctx_size" -gt "$COMPACT_BUFFER_TOKENS" ] && compact_at=$(( 100 - COMPACT_BUFFER_TOKENS * 100 / ctx_size )) ;;
    *) compact_at=$o ;;
  esac
  set -- $CONTEXT_ROOM_CUTOFFS
  color_at $(( ctx_pi - compact_at )) $((-$1)) $((-$2)) $((-$3))  # negated: less room = higher
  P="${color}${ctx_pi}%${RST}"
  [ -n "$ctx_tok" ] && P="$P ${DIM}(${ctx_tok})${RST}"
}

part_dir() { # session folder down to the current folder; outside it, the last two folders
  if [ -n "$proj_dir" ] && [ "$proj_dir" != / ]; then
    case "$cwd" in
      "$proj_dir"|"$proj_dir"/*) P="${BLU}${proj_dir##*/}${cwd#"$proj_dir"}${RST}"; return ;;
    esac
  fi
  cwd_short
}

cwd_short() { # last two folders of $cwd, ~ for home -> $P
  local d rel p parent
  case "$cwd" in
    "$HOME") d="~" ;;
    "$HOME"/*) rel=${cwd#"$HOME"/}
               case "$rel" in */*) d="${rel%/*}"; d="${d##*/}/${rel##*/}" ;; *) d="~/$rel" ;; esac ;;
    *) p=${cwd%/}; parent=${p%/*}; parent=${parent##*/}
       if [ -n "$parent" ]; then d="$parent/${p##*/}"; else d="/${p##*/}"; fi ;;
  esac
  P="${BLU}${d}${RST}"
}

part_project() { # project folder, only when Claude is working outside it
  [ -n "$proj_dir" ] && [ -n "$cwd" ] && [ "$cwd" != "$proj_dir" ] && [ "${cwd#"$proj_dir"/}" = "$cwd" ] &&
    P="${ORG}${ICON_PROJECT} ${proj_dir##*/}${RST}"
}

git_status() { # one git call, parsed once -> $br $ahead $behind $stash $staged $changed
  [ -n "$git_checked" ] && return
  git_checked=1 br=""
  find_repo; [ -z "$repo_top" ] && return
  local l a b oid=""
  ahead=0 behind=0 stash=0 staged=0 changed=0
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
  [ "$br" = "(detached)" ] && br=$oid
}

part_branch() { # branch ↑ahead ↓behind
  git_status; [ -z "$br" ] && return
  P="${YEL}${br}${RST}"
  [ "$ahead" -gt 0 ]  && P+=" ${GRN}↑${ahead}${RST}"
  [ "$behind" -gt 0 ] && P+=" ${RED}↓${behind}${RST}"
}

part_files() { # *changed +staged ≡stashes; hidden when the tree is clean
  git_status; [ -z "$br" ] && return
  local f=""
  [ "$changed" -gt 0 ] && f="${RED}*${changed}${RST}"
  [ "$staged" -gt 0 ]  && f+="${f:+ }${GRN}+${staged}${RST}"
  [ "$stash" -gt 0 ]   && f+="${f:+ }${CYN}≡${stash}${RST}"
  P=$f
}

part_venv() { [ -n "$VIRTUAL_ENV" ] && P="${CYN}${ICON_VENV}${VIRTUAL_ENV##*/}${RST}"; }

part_node() { # only runs node in folders with a package.json
  [ -f "$cwd/package.json" ] && command -v node >/dev/null && P="${GRN}${ICON_NODE}$(node -v 2>/dev/null)${RST}"
}

part_lines() { # hidden until something changes
  { [ "$add" != 0 ] || [ "$del" != 0 ]; } && P="${GRN}+${add}${RST} ${RED}-${del}${RST}"
}

part_worktree() { find_repo; [ -n "$wt" ] && P="${MAG}${ICON_WORKTREE} ${wt}${RST}"; }

part_time() { # session length, and "@time" = when the line was drawn (it only redraws after activity)
  dur_fmt "$dur_s"
  P="${DIM}${ICON_TIME} ${dur}${clock:+ @$clock}${RST}"
}

part_cost() {
  P="\$${cost_s}"
  [ -n "$burn" ] && P+=" ${DIM}(\$${burn}/h)${RST}"
}

part_effort() { # effort level, with an icon when extended thinking is on
  if [ -n "$eff" ]; then
    P="${DIM}effort${RST} $eff"
    [ "$think" = true ] && P+=" $ICON_THINK"
  elif [ "$think" = true ]; then
    P=$ICON_THINK
  fi
}

part_style() { [ -n "$os_name" ] && [ "$os_name" != "default" ] && P="${DIM}style${RST} ${os_name}"; }

part_vim() {
  case "$vim" in NORMAL) P="${BLU}[N]${RST}" ;; INSERT) P="${GRN}[I]${RST}" ;; esac
}

part_version() { [ -n "$ver" ] && P="${DIM}v${ver}${RST}"; }

# Usage bar for one limit: label, prefix of its variables (rl5_pi, rl5_e, ...), window length
bar() {
  local label=$1 k=$2 win=$3
  local pi_v=${k}_pi e_v=${k}_e rs_v=${k}_reset clk_v=${k}_clk
  local pi=${!pi_v} eighths=${!e_v} rs=${!rs_v} rclk=${!clk_v} w=$BAR_WIDTH
  # No data yet (normally until the first reply): draw an empty bar so the height stays fixed
  if [ -z "$pi" ]; then
    printf -v P '%s %s%*s%s %s --%%%s %swaiting for usage data%s' "$label" "$TRACK" "$w" "" "$RST" "$DIM" "$RST" "$DIM" "$RST"
    return
  fi
  usage_color "$pi"; local c=$color
  local full=$((eighths/8)) part=$((eighths%8)) parts=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")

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
    elif [ $i -eq $full ] && [ $part -gt 0 ]; then b+="${parts[$part]}"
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

  # Projection: usage at reset if the current rate holds; skipped early in the window
  if [ "$pi" -ge 100 ]; then
    r+="${RED}· limit reached${RST}"
  elif [ "$mark" -ge 0 ] && [ $((elapsed * 100)) -ge $((win * PROJECT_AFTER_PCT)) ] && [ "$pi" -gt 0 ]; then
    local proj=$(( pi * win / elapsed ))
    if [ $proj -ge 100 ]; then
      dur_fmt $(( (100-pi) * elapsed / pi ))
      r+="${RED}· limit in ~${dur} at this pace${RST}"
    else
      usage_color "$proj"
      r+="${color}· ~${proj}% by reset${RST}"
    fi
  fi
  printf -v P '%s %s%s%s %s%3s%%%s%s' "$label" "$c$TRACK" "$b" "$RST" "$c" "$pi" "$RST" "$r"
}
part_limit_5h() { bar "5h" rl5 18000; }
part_limit_7d() { bar "7d" rl7 604800; }

# ============================== Render ==============================

for spec in "${LINES[@]}"; do
  line="" group="" join=" "
  for tok in $spec "|"; do
    case "$tok" in
      ",") join=$DOT ;;
      "|") [ -n "$group" ] && line+="${line:+$SEP}$group"; group="" join=" " ;;
      *)   P=""
           if declare -F "part_$tok" >/dev/null; then "part_$tok"
           else P="${RED}?${tok}${RST}"; fi  # unknown part name in LINES
           [ -n "$P" ] && group+="${group:+$join}$P"
           join=" " ;;
    esac
  done
  printf '%s\n' "$line"
done
