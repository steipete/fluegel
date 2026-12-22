#!/usr/bin/env bash
set -euo pipefail
cli=${1:-dist/fluegel}
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
export HOME="$home" CFFIXED_USER_HOME="$home"

help_output=$("$cli" --help)
[[ "$help_output" == *'fluegel status'* ]]
for command in status run allow 'allow list' 'allow add' 'allow remove' \
  permissions 'permissions status' 'permissions request' audit 'audit list' \
  'allow add --path /bin/echo --permission reminders' 'permissions request reminders' \
  'allow remove --path /bin/echo' 'audit list --limit 1'; do
  read -r -a args <<< "$command"
  [[ "$("$cli" "${args[@]}" --help 2>&1)" == "$help_output" ]]
done

invalid() {
  local output code=0
  output=$("$cli" "$@" 2>&1) || code=$?
  [[ "$code" -eq 2 && -n "$output" ]] || {
    printf 'expected usage error, got %s (%s) for %s\n' "$code" "$output" "$*" >&2
    exit 1
  }
}

for command in 'run --' 'allow add --permission reminders --path' \
  'allow add --path /bin/echo --permission' 'allow remove --path' \
  'permissions status' 'permissions request' 'audit list --limit' \
  'allow add --path /bin/echo --permission reminders --name' \
  'allow add --path /bin/echo --permission reminders --permission' \
  'allow add --path /bin/echo --permission reminders --path' \
  'allow remove --path /bin/echo --path' 'audit list --limit 1 --limit'; do
  read -r -a args <<< "$command"
  invalid "${args[@]}"
  invalid "${args[@]}" ''
  invalid "${args[@]}" '  '
done
invalid allow add --path /bin/echo --permission reminders --permission unknown
invalid allow add --name --path /bin/echo --permission reminders
invalid allow list --path ''
invalid status --path ''
invalid permissions request reminders extra
invalid audit list --limit=
[[ ! -e "$home/Library/Application Support/Fluegel/bridge.token" ]]
