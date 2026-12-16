#!/bin/bash
# macOS notification when Claude needs you (Notification hook) or has finished (Stop hook).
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

# Pass text as arguments, so quotes in the message can't break the AppleScript
osascript -e 'on run argv' \
          -e 'display notification (item 1 of argv) with title (item 2 of argv) sound name "Glass"' \
          -e 'end run' "$msg" "$title" >/dev/null 2>&1
exit 0
