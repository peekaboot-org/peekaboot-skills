# Read health over time

Peekaboot samples the application's metrics and keeps them at several levels. Level 0 is the
finest tick, each higher level a coarser window:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/insights/config" | jq '.levels'
```

The data at a level summarises each metric over a window and names the problems it shows, such
as CPU running high or connections waiting for the pool:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl -G "$BASE/peekaboot/api/insights/data" --data-urlencode 'level=1' | jq '{level, count, problems}'
```

`count` is the number of samples. Level 1 takes one a minute by default, so `count: 0` means the
application has not run long enough to judge. With samples, an empty `problems` list means no
rule reached its threshold, and a rule whose series has no samples in the window is left out.
For a shorter window, add `--data-urlencode "since=<instant>"` with an ISO-8601 instant in UTC,
such as an hour ago.

To read the samples around an incident, add `view=full` and `series=<id>`. `timestamps` then holds
each sample's time, shared by every series. At level 0 a series' samples are its `values`. Above
level 0 `values` is null and the samples are in `stats`, one list per statistic, each aligned
with `timestamps` and holding null for a gap. Print one series' per-sample max between `SINCE` and
`UNTIL`, ISO-8601 instants in UTC, which the defaults below widen to everything:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
SERIES=${SERIES:-cpu.process}
SINCE=${SINCE:-2000-01-01T00:00:00Z}
UNTIL=${UNTIL:-2999-12-31T23:59:59Z}
peekaboot_curl -G "$BASE/peekaboot/api/insights/data" --data-urlencode 'level=1' --data-urlencode 'view=full' \
  --data-urlencode "series=$SERIES" --data-urlencode "since=$SINCE" \
  | jq -r --arg series "$SERIES" --arg until "$UNTIL" '
      .timestamps as $at | .series[$series].stats.max as $max
      | range($at | length) | select($at[.] <= ($until | fromdate) * 1000)
      | "\($at[.] / 1000 | todate) \($max[.])"'
```

Restarts and deployments are in the run history, newest first:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/lifecycle/runs" | jq '.runs[:3] | map({startedAt, running, uncleanExit, changed})'
```

`uncleanExit: true` means that run recorded no stop, as after a crash or a kill. `changed`
lists which of `version`, `branch` and `commit` differ from the run before.

## Calls to the health endpoint

From 1.8.0 Peekaboot keeps the last 24 hours of calls to `/peekaboot/api/health`, up to 10,000,
and drops them when the application restarts. Use them to see when health was asked for, how long
the answer took and whether a check timed out. Only calls to `/peekaboot/api/health` are listed.
The list is newest first. An older application answers 404 here and to every
`/peekaboot/api/health/history` request below, whatever `BASE` is:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/health/history" | jq -r '
  if (.calls | length) == 0 then "No call to /peekaboot/api/health in the last 24 hours."
  else .calls[:5] | map({start, durationMs, status, httpStatus, timedOut}) end'
```

`timedOut: true` means a check ran into the health deadline. Each call's `checks` lists every
check that is not a group, with its own `status`, `durationMs` and `timedOut`, and names a check
inside a group `group/check`. The checks of the slowest call of the last 24 hours, slowest first.
A check without a `durationMs`, null when Boot's health setup is not auto-configured, comes last:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/health/history?limit=10000" | jq -r '
  if (.calls | length) == 0 then "No call to /peekaboot/api/health in the last 24 hours."
  else .calls | max_by(.durationMs) | {id, durationMs, checks: (.checks | sort_by(.durationMs) | reverse | .[:3])} end'
```

The list leaves out each check's details, such as its error. Read them from that call by its
`id`, here for the slowest check of the slowest call. A call without checks prints
`Call <id> has no checks.`:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
SLOWEST=$(peekaboot_curl "$BASE/peekaboot/api/health/history?limit=10000" \
  | jq -r '.calls | max_by(.durationMs) // empty | "\(.id) \(.checks | max_by(.durationMs).name // "")"')
if [ -z "$SLOWEST" ]; then echo 'No call to /peekaboot/api/health in the last 24 hours.'
else read -r ID CHECK <<< "$SLOWEST"
  if [ -z "$CHECK" ]; then echo "Call $ID has no checks."
  else peekaboot_curl "$BASE/peekaboot/api/health/history/$ID" | jq --arg check "$CHECK" \
    '{check: $check} + (getpath($check | split("/") | map(["components", .]) | add) | {status, details})'
  fi
fi
```
