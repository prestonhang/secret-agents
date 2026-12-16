#!/bin/bash
# Claude Code notifications: a sound for each event, and a banner where Claude Code has none built in.
#   notify.sh permission | idle | done      (Claude Code passes the event as JSON on stdin)
case "$1" in
  permission) sound=Sosumi banner=1 ;;  # a permission prompt has waited ~6 seconds
  idle)       sound=Glass  banner=1 ;;  # Claude has waited ~60 seconds for your reply
  done)       sound=Pop    banner=0 ;;  # Claude finished a reply
  *) exit 0 ;;
esac

# Which app is Claude Code running in? macOS sets __CFBundleIdentifier for processes an app starts.
app=${__CFBundleIdentifier:-}
if [ -z "$app" ]; then
  case "$TERM_PROGRAM" in ghostty) app=com.mitchellh.ghostty ;; vscode) app=com.microsoft.VSCode ;; esac
fi

# Ghostty gets Claude Code's built-in banner for these events, so only add one elsewhere.
if [ "$banner" = 1 ] && [ "$app" != com.mitchellh.ghostty ]; then
  eval "$(jq -r '"msg=\(.message // "Needs your attention" | @sh)", "dir=\(.cwd // "" | @sh)", "sid=\(.session_id // "" | @sh)"' 2>/dev/null)"
  title="Claude Code${dir:+ · ${dir##*/}}"
  if command -v terminal-notifier >/dev/null; then
    # -activate brings the app forward on click; -group replaces this session's earlier banner
    terminal-notifier -title "$title" -message "${msg:-Needs your attention}" -group "claude-${sid:-x}" \
      ${app:+-activate "$app"} >/dev/null 2>&1
  else
    # Fallback: shows as Script Editor, which needs notifications allowed in System Settings
    osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title (item 2 of argv)' \
              -e 'end run' "${msg:-Needs your attention}" "$title" >/dev/null 2>&1
  fi
fi

afplay "/System/Library/Sounds/$sound.aiff" >/dev/null 2>&1
exit 0
