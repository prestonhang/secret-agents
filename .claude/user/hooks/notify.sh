#!/bin/bash
# Claude Code notifications. Claude Code's own banners are off (preferredNotifChannel), so this script decides.
#   notify.sh permission | idle | done      (Claude Code passes the event as JSON on stdin)
#   permission: banner + Sosumi   (a permission prompt has waited ~6 seconds)
#   idle:       banner with the default notification sound, once (Claude has waited ~60 seconds for your reply)
#   done:       Funk only         (Claude finished a reply)
case "$1" in
  permission) sound=Sosumi banner=1 banner_sound=0 ;;
  idle)       sound=       banner=1 banner_sound=1 ;;
  done)       sound=Funk   banner=0 banner_sound=0 ;;
  *) exit 0 ;;
esac
# The sound runs in the background so the hook returns at once: Claude Code shows a Ghostty banner only after it exits.
play() { [ -n "$sound" ] && afplay "/System/Library/Sounds/$sound.aiff" </dev/null >/dev/null 2>&1 & }
[ "$banner" = 1 ] || { play; exit 0; }

app=${__CFBundleIdentifier:-}
if [ -z "$app" ]; then
  case "$TERM_PROGRAM" in ghostty) app=com.mitchellh.ghostty ;; vscode) app=com.microsoft.VSCode ;; esac
fi

if [ "$app" = com.mitchellh.ghostty ]; then
  # Ghostty's native banner: Claude Code writes this sequence to the terminal, so clicking it opens this tab.
  jq -c '{terminalSequence: ("\u001b]777;notify;Claude Code"
      + (.cwd // "" | split("/") | last // "" | if . == "" then "" else " · " + . end)
      + ";" + (.message // "Needs your attention" | gsub("[;\u0007\u001b]"; " ")) + "\u0007")}' 2>/dev/null
else
  # VS Code, Xcode and others: a macOS banner that opens the app when clicked.
  eval "$(jq -r '"msg=\(.message // "Needs your attention" | @sh)", "dir=\(.cwd // "" | @sh)", "sid=\(.session_id // "" | @sh)"' 2>/dev/null)"
  title="Claude Code${dir:+ · ${dir##*/}}"
  if command -v terminal-notifier >/dev/null; then
    tn_sound=; [ "$banner_sound" = 1 ] && tn_sound=default
    terminal-notifier -title "$title" -message "${msg:-Needs your attention}" -group "claude-${sid:-x}" \
      ${tn_sound:+-sound "$tn_sound"} ${app:+-activate "$app"} >/dev/null 2>&1
  else
    extra=; [ "$banner_sound" = 1 ] && extra=' sound name "default"'
    osascript -e 'on run argv' -e "display notification (item 1 of argv) with title (item 2 of argv)$extra" \
              -e 'end run' "${msg:-Needs your attention}" "$title" >/dev/null 2>&1
  fi
fi
play
exit 0
