#!/bin/bash
# Claude Code status line
input=$(cat)

# Defaults in case the input is missing or malformed
model="?" model_id="" ctx_pct="" ctx_size=0 cwd="" proj_dir="" dur_ms=0 cost=0 add=0 del=0
wt="" eff="" think="" sname="" ver="" os_name="" vim="" rl5_pct="" rl5_reset="" rl7_pct="" rl7_reset=""

# Read every field in one jq pass
eval "$(jq -r '
  def s: tostring | @sh;
  "model=\(.model.display_name // "?" | s)",
  "model_id=\(.model.id // "" | s)",
  "ctx_pct=\(.context_window.used_percentage // "" | s)",
  "ctx_size=\(.context_window.context_window_size // 0 | s)",
  "cwd=\(.workspace.current_dir // .cwd // "" | s)",
  "proj_dir=\(.workspace.project_dir // "" | s)",
  "dur_ms=\(.cost.total_duration_ms // 0 | floor | s)",
  "cost=\(.cost.total_cost_usd // 0 | s)",
  "add=\(.cost.total_lines_added // 0 | s)",
  "del=\(.cost.total_lines_removed // 0 | s)",
  "wt=\(.worktree.name // .workspace.git_worktree // "" | s)",
  "eff=\(.effort.level // "" | s)",
  "think=\(.thinking.enabled // "" | s)",
  "sname=\(.session_name // "" | s)",
  "ver=\(.version // "" | s)",
  "os_name=\(.output_style.name // "" | s)",
  "vim=\(.vim.mode // "" | s)",
  "rl5_pct=\(.rate_limits.five_hour.used_percentage // "" | s)",
  "rl5_reset=\(.rate_limits.five_hour.resets_at // "" | s)",
  "rl7_pct=\(.rate_limits.seven_day.used_percentage // "" | s)",
  "rl7_reset=\(.rate_limits.seven_day.resets_at // "" | s)"
' <<<"$input" 2>/dev/null)"

RST=$'\033[0m'; DIM=$'\033[2m'
RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; ORG=$'\033[38;5;208m'
MAG=$'\033[35m'; CYN=$'\033[36m'; BLU=$'\033[34m'; FGRN=$'\033[38;5;71m'
SEP=" ${DIM}|${RST} "; DOT=" ${DIM}·${RST} "
TRACK=$'\033[48;5;237m'              # bar track: gray background behind the fill
MARK=$'\033[38;5;252;48;5;237m'      # time marker on the empty track
MARKFILL=$'\033[38;5;252m'           # time marker inside the fill

# pct -> color (green <70, yellow >=70, orange >=80, red >=90)
pct_color() {
  local p=${1%.*}; p=${p:-0}
  if   [ "$p" -ge 90 ]; then printf '%s' "$RED"
  elif [ "$p" -ge 80 ]; then printf '%s' "$ORG"
  elif [ "$p" -ge 70 ]; then printf '%s' "$YEL"
  else printf '%s' "$FGRN"; fi
}
dur_fmt() { # secs -> 2d3h / 1h40m / 12m
  local t=$1
  if   [ "$t" -ge 86400 ]; then printf '%dd%dh' $((t/86400)) $(((t%86400)/3600))
  elif [ "$t" -ge 3600 ];  then printf '%dh%dm' $((t/3600)) $(((t%3600)/60))
  else printf '%dm' $((t/60)); fi
}
tok_fmt() { # tokens -> 82k / 1M / 1.5M
  awk -v t="$1" 'BEGIN{ if (t>=1000000) { m=t/1000000; if (m==int(m)) printf "%dM", m; else printf "%.1fM", m } else printf "%dk", t/1000 }'
}

# Model, colored by family
case "$(printf '%s %s' "$model_id" "$model" | tr 'A-Z' 'a-z')" in
  *opus*)   mc=$MAG ;;
  *sonnet*) mc=$CYN ;;
  *haiku*)  mc=$GRN ;;
  *)        mc=$BLU ;;
esac
model=${model% (*)}  # drop suffixes like "(1M context)"; the context size already shows it
out="${mc}${model}${RST}"

# Context usage, colored by distance to auto-compact (red = compacting or about to).
# Claude Code doesn't send the compact point, so it's estimated: the window minus a
# reserved buffer (check yours with /context). CLAUDE_AUTOCOMPACT_PCT_OVERRIDE wins if set.
COMPACT_BUFFER_TOKENS=45000
pi=$(printf '%.0f' "${ctx_pct:-0}" 2>/dev/null || echo 0)
if [ -n "$CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" ]; then
  compact_at=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE%.*}
elif [ "${ctx_size%.*}" -gt "$COMPACT_BUFFER_TOKENS" ] 2>/dev/null; then
  compact_at=$(( 100 - COMPACT_BUFFER_TOKENS * 100 / ${ctx_size%.*} ))
else
  compact_at=80
fi
room=$(( compact_at - pi ))  # percentage points left before compacting
if   [ $room -le 5 ];  then cc=$RED
elif [ $room -le 10 ]; then cc=$ORG
elif [ $room -le 20 ]; then cc=$YEL
else cc=$FGRN; fi
ctx="${cc}${pi}%${RST}"
if [ "${ctx_size%.*}" -gt 0 ] 2>/dev/null; then
  used=$(awk -v p="${ctx_pct:-0}" -v s="$ctx_size" 'BEGIN{printf "%d", p*s/100}')
  ctx="$ctx ${DIM}($(tok_fmt "$used")/$(tok_fmt "$ctx_size"))${RST}"
fi
out="$out$SEP$ctx"

# Directory: last two components, ~ for home
case "$cwd" in
  "$HOME") d="~" ;;
  "$HOME"/*) rel=${cwd#"$HOME"/}; case "$rel" in */*) d="${rel%/*}"; d="${d##*/}/${rel##*/}" ;; *) d="~/$rel" ;; esac ;;
  *) d=$(awk -F/ '{n=NF; if(n>=2 && $(n-1)!="") print $(n-1)"/"$n; else print "/"$n}' <<<"$cwd") ;;
esac
loc="${BLU}${d}${RST}"

# Project folder, shown only when Claude is working outside it
if [ -n "$proj_dir" ] && [ -n "$cwd" ] && [ "$cwd" != "$proj_dir" ] && [ "${cwd#"$proj_dir"/}" = "$cwd" ]; then
  loc="$loc ${ORG}⌂ $(basename "$proj_dir")${RST}"
fi

# Git: one status call gives branch, ahead/behind, stashes and file states
if [ -n "$cwd" ] && gd=$(git --no-optional-locks -C "$cwd" rev-parse --path-format=absolute --git-dir --git-common-dir --show-toplevel 2>/dev/null); then
  { read -r git_dir; read -r git_common; read -r git_top; } <<<"$gd"
  [ -z "$wt" ] && [ "$git_dir" != "$git_common" ] && wt=$(basename "$git_top")
  eval "$(git --no-optional-locks -C "$cwd" status --porcelain=v2 --branch --show-stash 2>/dev/null | awk '
    /^# branch.oid /  { oid=substr($3,1,7) }
    /^# branch.head / { head=$3 }
    /^# branch.ab /   { ahead=substr($3,2); behind=substr($4,2) }
    /^# stash /       { stash=$3 }
    /^[12] /          { x=substr($2,1,1); y=substr($2,2,1); if (x!=".") staged++; if (y!=".") changed++ }
    /^u /             { changed++ }
    /^\? /            { changed++ }
    END {
      if (head=="(detached)") head=oid
      printf "br=%s ahead=%d behind=%d stash=%d staged=%d changed=%d\n", head, ahead, behind, stash, staged, changed
    }')"
  g="${YEL}${br}${RST}"
  [ "$changed" -gt 0 ] && g="$g${RED}*${changed}${RST}"
  [ "$staged" -gt 0 ]  && g="$g ${GRN}+${staged}${RST}"
  [ "$stash" -gt 0 ]   && g="$g ${CYN}≡${stash}${RST}"
  [ "$ahead" -gt 0 ]   && g="$g ${GRN}↑${ahead}${RST}"
  [ "$behind" -gt 0 ]  && g="$g ${RED}↓${behind}${RST}"
  loc="$loc ${DIM}(${RST}${g}${DIM})${RST}"
fi

# Python venv / Node version
[ -n "$VIRTUAL_ENV" ] && loc="$loc ${CYN}🐍$(basename "$VIRTUAL_ENV")${RST}"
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

# Session: time, cost, burn rate (after 5 min, when it has settled), effort/thinking, style, vim, version, name
dur_s=$(( ${dur_ms:-0} / 1000 ))
# "@time" = when these numbers were drawn; the line only redraws after activity
tail="${DIM}⏱ $(dur_fmt "$dur_s") @$(date '+%-I:%M%p')${RST} $(printf '$%.2f' "$cost")"
[ "$dur_s" -ge 300 ] && tail="$tail ${DIM}($(awk -v c="$cost" -v s="$dur_s" 'BEGIN{printf "$%.2f/h", c*3600/s}'))${RST}"
if [ -n "$eff" ]; then
  tail="$tail${DOT}${DIM}effort${RST} $eff"
  [ "$think" = true ] && tail="$tail${DIM}+thinking${RST}"
elif [ "$think" = true ]; then
  tail="$tail${DOT}${DIM}thinking${RST}"
fi
[ -n "$os_name" ] && [ "$os_name" != "default" ] && tail="$tail${DOT}${DIM}style${RST} ${os_name}"
case "$vim" in NORMAL) tail="$tail ${BLU}[N]${RST}" ;; INSERT) tail="$tail ${GRN}[I]${RST}" ;; esac
[ -n "$ver" ] && tail="$tail${DOT}${DIM}v${ver}${RST}"
[ -n "$sname" ] && tail="$tail${DOT}${DIM}$(n=$sname; [ ${#n} -gt 28 ] && n="${n:0:27}…"; printf '%s' "$n")${RST}"
out="$out$SEP$tail"

printf '%s\n' "$out"

# Progress bars
bar() { # label pct resets_at clock_fmt window_secs
  local label=$1 p=$2 rs=$3 fmt=$4 win=$5
  # No data yet (normally until the first reply): draw an empty bar so the height stays fixed
  if [ -z "$p" ]; then
    printf '%s %s%*s%s %s --%%%s %swaiting for usage data%s\n' "$label" "$TRACK" 20 "" "$RST" "$DIM" "$RST" "$DIM" "$RST"
    return
  fi
  local pi; pi=$(printf '%.0f' "$p")
  local c; c=$(pct_color "$pi")
  local now; now=$(date +%s)
  local w=20

  # Fill in eighths of a cell (0.625% steps); any usage above 0 shows a sliver
  local eighths
  eighths=$(awk -v p="$p" 'BEGIN{e=int(p*160/100+0.5); if(e>160)e=160; if(p>0&&e<1)e=1; print e}')
  local full=$((eighths/8)) part=$((eighths%8))
  local parts=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")

  # Time marker: where "now" sits in the window. Fill past it = using faster than time passes
  local mark=-1 elapsed=0 left=0
  if [ -n "$rs" ] && [ -n "$win" ]; then
    left=$((rs - now)); elapsed=$((win - left))
    [ "$elapsed" -gt 0 ] && [ "$left" -gt 0 ] && mark=$((elapsed * w / win))
  fi

  local b="" i used_end=$full
  [ $part -gt 0 ] && used_end=$((full+1))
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
    cd=$(printf '%-6s' "$(dur_fmt $left)")
    clk=$(printf '%-14s' "($(date -r "$rs" "+$fmt" 2>/dev/null))")
    r=" ${DIM}resets in ${cd} ${clk}${RST}"
  fi

  # Projection: usage at reset if the current rate holds
  # Skip the first 5% of the window, when there is too little data to project
  if [ "$pi" -ge 100 ]; then
    r="$r${RED}· limit reached${RST}"
  elif [ "$mark" -ge 0 ] && [ $((elapsed * 20)) -ge "$win" ] && [ "$pi" -gt 0 ]; then
    local proj=$(( pi * win / elapsed ))
    if [ $proj -ge 100 ]; then
      local eta=$(( (100-pi) * elapsed / pi ))
      r="$r${RED}· limit in ~$(dur_fmt $eta) at this pace${RST}"
    else
      r="$r$(pct_color $proj)· ~${proj}% by reset${RST}"
    fi
  fi
  printf '%s %s%s%s %s%3s%%%s%s\n' "$label" "$c$TRACK" "$b" "$RST" "$c" "$pi" "$RST" "$r"
}
bar "5h" "$rl5_pct" "$rl5_reset" "%a %-I:%M%p" 18000
bar "7d" "$rl7_pct" "$rl7_reset" "%a %-I:%M%p" 604800

