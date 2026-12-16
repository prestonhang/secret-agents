#!/bin/bash
# Desktop notification when Claude needs you (Notification hook) or has finished (Stop hook).
# Claude Code passes the event as JSON on stdin.
eval "$(jq -r '
  "event=\(.hook_event_name // "" | @sh)",
  "msg=\(.message // "" | @sh)",
  "dir=\(.cwd // "" | @sh)"' 2>/dev/null)"

case "$event" in
  Stop)         msg="Finished" ;;
  Notification) msg=${msg:-"Needs your attention"} ;;
  *)            msg=${msg:-"Claude Code"} ;;
esac
title="Claude Code${dir:+ · ${dir##*/}}"

# In Ghostty, ask the terminal to post the notification (escape code OSC 777): it shows with
# Ghostty's name and icon, and clicking it opens the right tab. Needs the session's terminal,
# so background sessions and other terminals fall back to AppleScript (shown as Script Editor).
clean() { printf '%s' "${1//[;$'\a'$'\033']/ }"; }  # the code uses ; and BEL as separators
if [ "$TERM_PROGRAM" = ghostty ] && { printf '\033]777;notify;%s;%s\a' "$(clean "$title")" "$(clean "$msg")" > /dev/tty; } 2>/dev/null; then
  exit 0
fi

# Pass text as arguments, so quotes in the message can't break the AppleScript
osascript -e 'on run argv' \
          -e 'display notification (item 1 of argv) with title (item 2 of argv) sound name "Glass"' \
          -e 'end run' "$msg" "$title" >/dev/null 2>&1
exit 0
