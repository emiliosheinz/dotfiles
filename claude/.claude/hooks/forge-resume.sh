#!/usr/bin/env bash
# SessionStart(compact) hook: re-inject the active Forge state.md after a compaction.
# Never fails the session: any error exits 0 with no output.

trap 'exit 0' ERR
set -o pipefail

input=$(cat 2>/dev/null) || exit 0

field() {
  if command -v jq >/dev/null 2>&1; then
    jq -r --arg k "$1" '.[$k] // empty' <<<"$input" 2>/dev/null
  else
    sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" <<<"$input" | head -n1
  fi
}

cwd=$(field cwd)
[[ -n $cwd ]] || cwd=$PWD
specs="$cwd/.specs"
[[ -d $specs ]] || exit 0

is_finished() {
  grep -qiE '^\|[[:space:]]*Auto stage[[:space:]]*\|[[:space:]]*done[[:space:]]*\|' "$1" && return 0
  awk '/^## /{h=($0 ~ /^## Handoff/)} h && /^- Next:/' "$1" | grep -qiE 'shipped|complete'
}

candidates=()
for f in "$specs"/*/state.md; do
  [[ -f $f ]] && ! is_finished "$f" && candidates+=("$f")
done
(( ${#candidates[@]} )) || exit 0

# Prefer the slug this session touched last (from its transcript); else the newest state.md.
state=""
transcript=$(field transcript_path)
if [[ -f $transcript ]]; then
  while read -r slug; do
    for f in "${candidates[@]}"; do
      [[ $f == "$specs/$slug/state.md" ]] && { state=$f; break 2; }
    done
  done < <(grep -oE '\.specs/[A-Za-z0-9._-]+/' "$transcript" 2>/dev/null | tail -r 2>/dev/null | sed 's|^\.specs/||; s|/$||' | awk '!seen[$0]++')
fi
[[ -n $state ]] || state=$(ls -t "${candidates[@]}" 2>/dev/null | head -n1)
[[ -n $state ]] || exit 0

body=$(cat -- "$state" 2>/dev/null) || exit 0
printf '%s\n\n%s\n\n%s\n' \
  "Context was compacted during a Forge run. Re-read the forge SKILL.md and the current phase's reference before acting. Treat Handoff as a hypothesis and reconcile it with git." \
  "$state" "$body"
exit 0
