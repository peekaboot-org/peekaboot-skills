#!/usr/bin/env bash
# Starts the test app, runs every bash block of SKILL.md and references/*.md against it before
# any traffic and again after it, and holds each run to tests/recipes/expected/.
#
#   check.sh <test-app.jar> [open|guarded]
#
# In guarded mode the app starts with Peekaboot's guard armed, and every block gets credentials.
set -euo pipefail

usage='usage: check.sh <test-app.jar> [open|guarded]'
jar=${1:?$usage}
mode=${2:-open}
case "$mode" in
  open | guarded) ;;
  *)
    echo "$usage" >&2
    exit 2
    ;;
esac
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
skill="$repo/skills/peekaboot"
expected="$repo/tests/recipes/expected"
readonly PORT=8090
# The test app serves under a context path, so every block proves it builds its URLs from BASE.
export BASE="http://localhost:$PORT/shop"

# The array stays empty in open mode, so check.sh's own Peekaboot calls take no credentials there.
peekaboot_auth=()
app_command=(java -jar "$jar")
if [ "$mode" = guarded ]; then
  export PEEKABOOT_USER=agent
  PEEKABOOT_PASSWORD=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
  export PEEKABOOT_PASSWORD
  peekaboot_auth=(-u "$PEEKABOOT_USER:$PEEKABOOT_PASSWORD")
  app_command=(env "PEEKABOOT_SECURITY_PASSWORD=$PEEKABOOT_PASSWORD" "${app_command[@]}" --peekaboot.security.enabled=true --peekaboot.security.username=agent)
else
  unset PEEKABOOT_USER PEEKABOOT_PASSWORD
fi

shopt -s nullglob
files=("$skill/SKILL.md" "$skill"/references/*.md)

# expectations_for <markdown file> <state>
expectations_for() {
  echo "$expected/$(basename "$1" .md).$2"
}

missing=0
for file in "${files[@]}"; do
  for state in empty populated; do
    if [ ! -f "$(expectations_for "$file" "$state")" ]; then
      echo "missing $(expectations_for "$file" "$state")" >&2
      missing=1
    fi
  done
done
for expectation in "$expected"/*; do
  name=$(basename "$expectation")
  name=${name%.*}
  if [ "$name" != SKILL ] && [ ! -f "$skill/references/$name.md" ]; then
    echo "$expectation has no references/$name.md" >&2
    missing=1
  fi
done
[ "$missing" -eq 0 ]

# Only a refused connection (curl's exit 7) means the port is free. A listener that answers
# anything, or nothing within 5 s, holds it.
port_probe=0
curl -s -o /dev/null --max-time 5 "http://localhost:$PORT/" || port_probe=$?
if [ "$port_probe" -ne 7 ]; then
  echo "port $PORT is taken" >&2
  exit 1
fi

work=$(mktemp -d)
"${app_command[@]}" > "$work/app.log" 2>&1 &
app=$!
startup=

on_exit() {
  local status=$?
  if [ -n "$startup" ]; then
    kill "$startup" 2> /dev/null || true
  fi
  kill "$app" 2> /dev/null || true
  wait "$app" 2> /dev/null || true
  if [ "$status" -ne 0 ]; then
    echo "--- test app log" >&2
    cat "$work/app.log" >&2
  fi
  rm -rf "$work"
}
trap on_exit EXIT

# curl's retry is the wait for startup. It asks again once a second while the port refuses.
curl -s -o /dev/null -w '%{http_code}' --retry 90 --retry-connrefused --retry-delay 1 \
  "${peekaboot_auth[@]}" "$BASE/peekaboot/api" > "$work/startup-status" &
startup=$!
# Returns when curl is done or java has exited, whichever comes first.
wait -n "$startup" "$app" || true
if ! kill -0 "$app" 2> /dev/null; then
  echo "the test app exited during startup" >&2
  exit 1
fi
startup=
status=$(< "$work/startup-status")
if [ "$status" = 000 ]; then
  echo "GET $BASE/peekaboot/api never answered" >&2
  exit 1
fi
# Without this, a guard that never armed would let the guarded pass prove nothing.
if [ "$mode" = guarded ]; then
  anonymous=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$BASE/peekaboot/api") || true
  if [ "$anonymous" != 401 ]; then
    echo "GET $BASE/peekaboot/api without credentials answered $anonymous, expected 401" >&2
    exit 1
  fi
fi
if [ "$status" != 200 ]; then
  echo "GET $BASE/peekaboot/api answered $status; the test app needs a Peekaboot that serves the agent API" >&2
  exit 1
fi

# run_all <state>
run_all() {
  local file
  for file in "${files[@]}"; do
    "$repo/tests/recipes/run.sh" "$file" "$(expectations_for "$file" "$1")"
  done
}

# run_one <reference name> <expectation suffix>, with REQUEST from the caller's environment
run_one() {
  "$repo/tests/recipes/run.sh" "$skill/references/$1.md" "$expected/$1.$2"
}

# Before any traffic. A recipe that takes a request gets one Peekaboot never records.
export REQUEST=/peekaboot/api
run_all empty
unset REQUEST

# wait_for_events <count> <data line prefix> <what> <seconds>
# Reads the insights stream until it has sent <count> events whose data starts with the prefix.
wait_for_events() {
  local want=$1 prefix=$2 what=$3 seconds=$4 seen=0 line stream
  exec 3< <(curl -sN --max-time "$seconds" "${peekaboot_auth[@]}" "$BASE/peekaboot/api/insights/stream")
  stream=$!
  while [ "$seen" -lt "$want" ] && IFS= read -r line <&3; do
    # Spring 7.1 writes "data: {" where 7.0 wrote "data:{". Both are valid SSE.
    line=${line/#data: /data:}
    case "$line" in
      "$prefix"*) seen=$((seen + 1)) ;;
    esac
  done
  kill "$stream" 2> /dev/null || true
  exec 3<&-
  if [ "$seen" -lt "$want" ]; then
    echo "saw $seen $what in $seconds s, expected $want" >&2
    exit 1
  fi
}

# Every rate counts from the first level-0 sample, so traffic before it never shows in the
# insights data.
wait_for_events 1 'data:{"epochMs":' 'level-0 ticks' 30

# expect_status <status> <path>
expect_status() {
  local got
  got=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$BASE$2") || true
  if [ "$got" != "$1" ]; then
    echo "GET $2 answered $got, expected $1" >&2
    exit 1
  fi
}
expect_status 500 /orders/42
expect_status 500 /orders/42
expect_status 500 /orders/42
expect_status 200 /reports/monthly
expect_status 200 /reports/monthly
expect_status 200 /inventory/sync
expect_status 404 /no-such-page
expect_status 200 '/orders/new?quantity=many'
# Peekaboot records only calls to its health endpoint, so health-over-time.populated needs one.
health=$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 "${peekaboot_auth[@]}" "$BASE/peekaboot/api/health") || true
if [ "$health" != 200 ]; then
  echo "GET /peekaboot/api/health answered $health, expected 200" >&2
  exit 1
fi

# Level 1 of the insights data takes a sample a minute. By the second rollup after the traffic,
# a level-1 sample holds it and every span of it has been exported.
wait_for_events 2 'data:{"level":1,' 'level-1 rollups' 180

run_all populated
# STATUS is the one recipe variable that adds a curl flag, and zsh does not split it like bash.
STATUS=500 run_one slow-or-failing-routes populated
# A ROUTE from the caller replaces the default, whose own } must not end up behind it.
ROUTE=/reports/monthly run_one slow-or-failing-routes own-route
REQUEST=/no-such-page run_one debug-a-500 not-found
REQUEST='/orders/new?quantity=many' run_one debug-a-500 invalid-form
REQUEST=/catalog.css run_one debug-a-500 static-file

# A stale credential pair in the environment must not break a block against an open Peekaboot.
if [ "$mode" = open ]; then
  PEEKABOOT_USER=stale PEEKABOOT_PASSWORD=stale \
    "$repo/tests/recipes/run.sh" "$skill/SKILL.md" "$(expectations_for "$skill/SKILL.md" populated)"
fi

# log-search.populated forbids the app's "sync skipped" WARN on the pages its recipe reads with
# q=timeout. That proves the q filter only while the same two pages without q hold that line.
unfiltered=$(curl -s --max-time 10 "${peekaboot_auth[@]}" -G "$BASE/peekaboot/api/logs" --data-urlencode 'level=WARN')
cursor=$(jq -r '.next // empty' <<< "$unfiltered")
messages=$(jq -r '.logs[].message' <<< "$unfiltered")
if [ -n "$cursor" ]; then
  messages+=$'\n'$(curl -s --max-time 10 "${peekaboot_auth[@]}" -G "$BASE/peekaboot/api/logs" --data-urlencode 'level=WARN' \
    --data-urlencode "cursor=$cursor" | jq -r '.logs[].message')
fi
if ! grep -q '^Supplier feed sync skipped$' <<< "$messages"; then
  echo "no 'sync skipped' WARN line without q=timeout, so log-search.populated proves nothing" >&2
  exit 1
fi

echo "ok: every block holds before and after traffic"
