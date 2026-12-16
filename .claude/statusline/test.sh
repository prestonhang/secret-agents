#!/bin/bash
# Run the status line on saved sample inputs and check the output.
# Usage: .claude/statusline/test.sh [-v]   (-v prints each rendered status line)
# In a <name>.expect file, each line must appear in the output; @RED@text must appear in
# red, @GRN@text in green, and @NOT@text must not appear. See the README for the fixture format.
here=$(cd "$(dirname "$0")" && pwd)
script="$here/statusline-command.sh"
repo=$(git -C "$here" rev-parse --show-toplevel)
now=$(date +%s)
verbose=0; [ "$1" = "-v" ] && verbose=1
fail=0 passed=0 total=0

for fx in "$here"/test/fixtures/*.json; do
  name=$(basename "$fx" .json); total=$((total+1))
  # Fill in the repo path, turn "resets_in" (seconds from now) into a real timestamp,
  # and pull out "_env": {"VAR": "value"} as environment variables for this run
  input=$(sed "s#@REPO@#$repo#g" "$fx")
  envs=()
  if jq -e . >/dev/null 2>&1 <<<"$input"; then
    while IFS= read -r kv; do [ -n "$kv" ] && envs+=("$kv"); done \
      < <(jq -r '._env // {} | to_entries[] | "\(.key)=\(.value)"' <<<"$input")
    input=$(jq -c --argjson now "$now" 'del(._env) | walk(if type=="object" and has("resets_in") then .resets_at=($now+.resets_in)|del(.resets_in) else . end)' <<<"$input")
  fi
  start=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
  # Clear variables the script reads, so your shell doesn't change the results
  raw=$(env -u VIRTUAL_ENV -u CLAUDE_AUTOCOMPACT_PCT_OVERRIDE ${envs[@]+"${envs[@]}"} bash "$script" <<<"$input" 2>"$here/test/.stderr"); code=$?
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
      if [[ $want == @NOT@* ]]; then
        grep -qF -- "${want#@NOT@}" <<<"$out" && problems+=("should not show: ${want#@NOT@}")
      elif [[ $want == @RED@* ]]; then
        grep -qF $'\033[31m'"${want#@RED@}" <<<"$raw" || problems+=("not red: ${want#@RED@}")
      elif [[ $want == @GRN@* ]]; then
        grep -qF $'\033[38;5;71m'"${want#@GRN@}" <<<"$raw" || problems+=("not green: ${want#@GRN@}")
      else
        grep -qF -- "$want" <<<"$out" || problems+=("missing: $want")
      fi
    done < "$here/test/fixtures/$name.expect"
  fi
  if [ ${#problems[@]} -eq 0 ]; then passed=$((passed+1)); printf '\033[32mPASS\033[0m %-14s %4sms\n' "$name" "$ms"
  else printf '\033[31mFAIL\033[0m %-14s %4sms\n' "$name" "$ms"; printf '     - %s\n' "${problems[@]}"; fail=1; fi
  [ $verbose -eq 1 ] && { printf '%s\n' "$raw" | sed 's/^/     /'; echo; }
done
rm -f "$here/test/.stderr"
echo "$passed/$total passed"
exit $fail
