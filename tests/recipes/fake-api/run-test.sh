#!/usr/bin/env bash
# Runs the recipe a case is about, debug-a-500.md unless run_case names another, through run.sh
# against server.py's canned answers, one case per file in expected/, so each of the recipes' branches
# is held to its own output. Prints one line per case.
set -euo pipefail
# The blocks fall back to their own values only when the caller has none.
unset REQUEST ROUTE STATUS T

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
references="$here/../../../skills/peekaboot/references"
work=$(mktemp -d)
server=
stop_server() {
  if [ -n "$server" ]; then
    kill "$server" 2> /dev/null || true
    wait "$server" 2> /dev/null || true
  fi
  rm -rf "$work"
}
trap stop_server EXIT
failures=0

# fails_problem <run.sh status> <.fails file> <stdout file> <stderr file>: says what is wrong, empty
# when run.sh failed with every line of the .fails file in its stderr, or in its stdout for a line
# that starts with >.
fails_problem() {
  local line stream=$4 name=stderr
  if [ "$1" -eq 0 ]; then
    echo "run.sh passed"
    return
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '' | '#'*) continue ;;
      '>'*) line=${line#>} stream=$3 name=stdout ;;
      *) stream=$4 name=stderr ;;
    esac
    if ! grep -Eq -- "$line" "$stream"; then
      echo "$name lacks $line: $(< "$stream")"
      return
    fi
  done < "$2"
}

# server.py prints its port once it listens, so reading that line is the wait for readiness.
mkfifo "$work/port"
python3 -I "$here/server.py" > "$work/port" &
server=$!
if ! read -r -t 10 port < "$work/port"; then
  echo "FAIL fake-api: server.py printed no port"
  exit 1
fi

# run_case <expectations file> <shell>: runs the recipe's blocks in that shell against the case's
# canned answers and prints one line.
run_case() {
  local expectations=$1 shell=$2 name kind label base reference status=0 problem
  name=$(basename "$expectations")
  kind=${name##*.}
  name=${name%.*}
  label=$name
  [ "$shell" = bash ] || label="$name ($shell)"
  if [[ "$name" == guarded* ]]; then
    export PEEKABOOT_USER=agent PEEKABOOT_PASSWORD='p@ss word$:x'
  else
    unset PEEKABOOT_USER PEEKABOOT_PASSWORD
  fi
  case "$name" in
    compare-* | span-tree) reference=$references/slow-or-failing-routes.md ;;
    logs-*) reference=$references/log-search.md ;;
    *) reference=$references/debug-a-500.md ;;
  esac
  # Nothing listens on port 1.
  if [ "$name" = refused-connection ]; then
    base=http://127.0.0.1:1
  else
    base=http://127.0.0.1:$port/$name
  fi
  if [ "$kind" = fails ]; then
    # run.sh would read the .fails lines as output patterns, so it gets none.
    RECIPE_SHELL=$shell BASE=$base "$here/../run.sh" "$reference" /dev/null > "$work/stdout" 2> "$work/stderr" || status=$?
    problem=$(fails_problem "$status" "$expectations" "$work/stdout" "$work/stderr")
  else
    RECIPE_SHELL=$shell BASE=$base "$here/../run.sh" "$reference" "$expectations" > /dev/null 2> "$work/stderr" || status=$?
    problem=
    [ "$status" -eq 0 ] || problem=$(< "$work/stderr")
  fi
  if [ -z "$problem" ]; then
    echo "ok   $label"
  else
    echo "FAIL $label: $problem"
    failures=$((failures + 1))
  fi
}

# A .expected file must pass. A .fails file must make run.sh fail with every one of its lines
# (extended regexes, # lines skipped) in the stderr, or in the stdout when it starts with >.
for expectations in "$here"/expected/*.expected "$here"/expected/*.fails; do
  run_case "$expectations" bash
done

# zsh, macOS's default shell, does not split an unquoted ${VAR:+-flag "value"} the way bash does,
# and the guarded case is the one that sends such a flag.
if command -v zsh > /dev/null; then
  run_case "$here/expected/guarded.expected" zsh
else
  echo "skip guarded (zsh): zsh is not on PATH"
fi

[ "$failures" -eq 0 ]
