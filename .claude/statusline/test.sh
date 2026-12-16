#!/bin/bash
# Run the status line on saved sample inputs and check the output.
# Usage: .claude/statusline/test.sh [-v]   (-v prints each rendered status line)
here=$(cd "$(dirname "$0")" && pwd)
script="$here/statusline-command.sh"
repo=$(git -C "$here" rev-parse --show-toplevel)
now=$(date +%s)
verbose=0; [ "$1" = "-v" ] && verbose=1
fail=0

for fx in "$here"/test/fixtures/*.json; do
  name=$(basename "$fx" .json)
  # Fill in the repo path, and turn "resets_in" (seconds from now) into a real timestamp
  input=$(sed "s#@REPO@#$repo#g" "$fx")
  if jq -e . >/dev/null 2>&1 <<<"$input"; then
    input=$(jq -c --argjson now "$now" 'walk(if type=="object" and has("resets_in") then .resets_at=($now+.resets_in)|del(.resets_in) else . end)' <<<"$input")
  fi
  start=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
  raw=$(bash "$script" <<<"$input" 2>"$here/test/.stderr"); code=$?
  ms=$(( $(perl -MTime::HiRes=time -e 'printf "%d", time*1000') - start ))
  out=$(sed $'s/\x1b\\[[0-9;]*m//g' <<<"$raw")
  problems=()
  [ $code -ne 0 ] && problems+=("exit code $code")
  [ -s "$here/test/.stderr" ] && problems+=("stderr: $(head -1 "$here/test/.stderr")")
  lines=$(printf '%s\n' "$raw" | wc -l | tr -d ' ')
  [ "$lines" -ne 4 ] && problems+=("expected 4 lines, got $lines")
  if [ -f "$here/test/fixtures/$name.expect" ]; then
    while IFS= read -r want; do
      [ -z "$want" ] && continue
      if [[ $want == @RED@* ]]; then
        grep -qF $'\033[31m'"${want#@RED@}" <<<"$raw" || problems+=("not red: ${want#@RED@}")
      else
        grep -qF -- "$want" <<<"$out" || problems+=("missing: $want")
      fi
    done < "$here/test/fixtures/$name.expect"
  fi
  if [ ${#problems[@]} -eq 0 ]; then printf '\033[32mPASS\033[0m %-14s %4sms\n' "$name" "$ms"
  else printf '\033[31mFAIL\033[0m %-14s %4sms\n' "$name" "$ms"; printf '     - %s\n' "${problems[@]}"; fail=1; fi
  [ $verbose -eq 1 ] && { printf '%s\n' "$raw" | sed 's/^/     /'; echo; }
done
rm -f "$here/test/.stderr"
exit $fail
