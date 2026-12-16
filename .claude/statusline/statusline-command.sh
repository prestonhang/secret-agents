#!/bin/bash
# Claude Code status line
input=$(cat)
j() { echo "$input" | jq -r "$1" 2>/dev/null; }

RST=$'\033[0m'; DIM=$'\033[2m'
RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; ORG=$'\033[38;5;208m'
MAG=$'\033[35m'; CYN=$'\033[36m'; BLU=$'\033[34m'; FGRN=$'\033[38;5;71m'
SEP=" ${DIM}|${RST} "
TRACK=$'\033[48;5;237m'  # bar track: gray background behind the fill

# pct -> color (faint green <70, yellow >=70, orange >=80, red >=90)
pct_color() {
  local p=${1%.*}; p=${p:-0}
  if   [ "$p" -ge 90 ]; then printf '%s' "$RED"
  elif [ "$p" -ge 80 ]; then printf '%s' "$ORG"
  elif [ "$p" -ge 70 ]; then printf '%s' "$YEL"
  else printf '%s' "$FGRN"; fi
}

# Model, colored by family
model=$(j '.model.display_name // "?"')
mid=$(j '.model.id // ""' | tr 'A-Z' 'a-z')
case "$mid$model" in
  *opus*|*Opus*)     mc=$MAG ;;
  *sonnet*|*Sonnet*) mc=$CYN ;;
  *haiku*|*Haiku*)   mc=$GRN ;;
  *)                 mc=$BLU ;;
esac
out="${mc}${model}${RST}"

# Context usage
size=$(j '.context_window.context_window_size // 0')
used_tok=$(j '.context_window.total_input_tokens // 0')
pct=$(j '.context_window.used_percentage // empty')
if [ -n "$pct" ]; then
  pi=$(printf '%.0f' "$pct")
  c=$(pct_color "$pi")
  out="$out$SEP${c}${pi}%${RST} ${DIM}($((used_tok/1000))k/$((size/1000))k)${RST}"
else
  out="$out$SEP${FGRN}0%${RST} ${DIM}(0k/$((size/1000))k)${RST}"
fi

# Directory (last two components)
cwd=$(j '.workspace.current_dir // .cwd // ""')
d=$(echo "$cwd" | awk -F/ '{n=NF; if(n>=2 && $(n-1)!="") print $(n-1)"/"$n; else print $n}')
loc="${BLU}${d}${RST}"

# Git branch + ahead/behind
if [ -n "$cwd" ] && git --no-optional-locks -C "$cwd" rev-parse --git-dir >/dev/null 2>&1; then
  br=$(git --no-optional-locks -C "$cwd" symbolic-ref --short HEAD 2>/dev/null || git --no-optional-locks -C "$cwd" rev-parse --short HEAD 2>/dev/null)
  ab=$(git --no-optional-locks -C "$cwd" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)
  behind=${ab%%[[:space:]]*}; ahead=${ab##*[[:space:]]}
  g="$br"
  # Dirty state: *changed +staged ≡stashes
  st=$(git --no-optional-locks -C "$cwd" status --porcelain 2>/dev/null)
  if [ -n "$st" ]; then
    staged=$(printf '%s\n' "$st" | grep -c '^[MADRC]')
    changed=$(printf '%s\n' "$st" | grep -c '^.[MD?]')
    [ "$changed" -gt 0 ] && g="$g${RED}*${changed}${RST}"
    [ "$staged" -gt 0 ] && g="$g ${GRN}+${staged}${RST}"
  fi
  stash=$(git --no-optional-locks -C "$cwd" stash list 2>/dev/null | wc -l | tr -d ' ')
  [ "${stash:-0}" -gt 0 ] && g="$g ${CYN}≡${stash}${RST}"
  [ -n "$ab" ] && [ "${ahead:-0}" -gt 0 ] && g="$g ${GRN}↑${ahead}${RST}"
  [ -n "$ab" ] && [ "${behind:-0}" -gt 0 ] && g="$g ${RED}↓${behind}${RST}"
  loc="$loc ${DIM}(${RST}${YEL}${g}${RST}${DIM})${RST}"
fi

# Python venv / Node version
[ -n "$VIRTUAL_ENV" ] && loc="$loc ${CYN}🐍$(basename "$VIRTUAL_ENV")${RST}"
if [ -f "$cwd/package.json" ] && command -v node >/dev/null; then
  loc="$loc ${GRN}⬢$(node -v 2>/dev/null)${RST}"
fi

# Session duration
dur_ms=$(j '.cost.total_duration_ms // 0'); dur_ms=${dur_ms%.*}
dur_s=$((dur_ms/1000))
if [ "$dur_s" -ge 3600 ]; then dur="$((dur_s/3600))h$(((dur_s%3600)/60))m"; else dur="$((dur_s/60))m"; fi

# Lines changed
add=$(j '.cost.total_lines_added // 0'); del=$(j '.cost.total_lines_removed // 0')
loc="$loc ${GRN}+${add}${RST} ${RED}-${del}${RST}"

# Worktree
wt=$(j '.worktree.name // .workspace.git_worktree // empty')
[ -n "$wt" ] && loc="$loc ${MAG}⎇ wt:${wt}${RST}"
out="$out$SEP$loc"

# Cost + effort
cost=$(j '.cost.total_cost_usd // 0')
tail="${DIM}⏱ ${dur}${RST} $(printf '$%.2f' "$cost")"
if [ "$dur_s" -ge 60 ]; then
  tail="$tail ${DIM}($(awk -v c="$cost" -v s="$dur_s" 'BEGIN{printf "$%.2f/h", c*3600/s}'))${RST}"
fi
eff=$(j '.effort.level // empty')
[ -n "$eff" ] && tail="$tail ${DIM}·${RST} effort: $eff"
ver=$(j '.version // empty'); [ -n "$ver" ] && tail="$tail ${DIM}· v${ver}${RST}"
os_name=$(j '.output_style.name // empty')
[ -n "$os_name" ] && [ "$os_name" != "default" ] && tail="$tail ${DIM}· style: ${os_name}${RST}"
vim=$(j '.vim.mode // empty')
case "$vim" in NORMAL) tail="$tail ${BLU}[N]${RST}" ;; INSERT) tail="$tail ${GRN}[I]${RST}" ;; esac
out="$out$SEP$tail"

printf '%s\n' "$out"

# Progress bars
bar() { # label pct resets_at fmt window_secs
  local label=$1 p=$2 rs=$3 fmt=$4 win=$5
  [ -z "$p" ] && return
  local pi; pi=$(printf '%.0f' "$p")
  local c; c=$(pct_color "$pi")
  # 20 cells x 8 eighths: each step is 0.625%, so small changes still move the bar
  local w=20 eighths
  eighths=$(awk -v p="$p" 'BEGIN{e=int(p*160/100+0.5); if(e>160)e=160; if(p>0&&e<1)e=1; print e}')
  local full=$((eighths/8)) part=$((eighths%8)) b="" i
  local parts=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")
  for ((i=0;i<full;i++)); do b+="█"; done
  if [ $full -lt $w ]; then
    b+="${parts[$part]:-}"; [ $part -gt 0 ] && i=$((full+1)) || i=$full
    for ((;i<w;i++)); do b+=" "; done
  fi
  local r=""
  [ -n "$rs" ] && r=" ${DIM}resets $(date -r "$rs" "+$fmt" 2>/dev/null)${RST}"
  # Pace: time until 100% at current rate vs. time until reset
  if [ -n "$win" ] && [ -n "$rs" ] && [ "$pi" -gt 0 ]; then
    local now elapsed left
    now=$(date +%s); elapsed=$((now - (rs - win))); left=$((rs - now))
    if [ "$elapsed" -ge 300 ] && [ "$left" -gt 0 ]; then
      local eta=$(( (100-pi) * elapsed / pi ))
      local et; if [ $eta -ge 3600 ]; then et="$((eta/3600))h$(((eta%3600)/60))m"; else et="$((eta/60))m"; fi
      if [ $eta -lt $left ]; then r="$r ${RED}· ~${et} left at current pace${RST}"
      else r="$r ${DIM}· on pace${RST}"; fi
    fi
  fi
  printf '%s %s%s%s %s%3s%%%s%s\n' "$label" "$c$TRACK" "$b" "$RST" "$c" "$pi" "$RST" "$r"
}
bar "5h" "$(j '.rate_limits.five_hour.used_percentage // empty')" "$(j '.rate_limits.five_hour.resets_at // empty')" "%-I:%M%p" 18000
bar "7d" "$(j '.rate_limits.seven_day.used_percentage // empty')" "$(j '.rate_limits.seven_day.resets_at // empty')" "%a %-I:%M%p"
