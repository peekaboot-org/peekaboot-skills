# Find slow or failing routes

The route list sums up requests, failures and latency per route over the traces Peekaboot
holds. The slowest first:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/routes" \
  | jq '.routes | sort_by(-.p95Ms) | .[:5] | map({method, route, count, errorCount, p95Ms, latestSlowTraceId, latestErrorTraceId,
      issueCounts: (.issueCounts | with_entries(select(.value > 0)))})'
```

`[]` means no request has been traced yet. Sort by `-.errorCount` to put the failing routes
first. `issueCounts` lists the issue types and how many of the route's requests carry each, and
leaves out the types it has none of.

Read the latest slow trace of the slowest route that has one. Its `summary.hotspots` names the
spans that spent longest on their own work, and `summary.issues` every issue on its spans, such
as slow spans, slow queries and repeated queries:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
T=$(peekaboot_curl "$BASE/peekaboot/api/routes" | jq -r '[.routes[] | select(.latestSlowTraceId)] | max_by(.p95Ms) | .latestSlowTraceId // empty')
if [ -z "$T" ]; then echo 'No route has a slow trace.'
else peekaboot_curl "$BASE/peekaboot/api/traces/$T" | jq '.summary | {durationMs, hotspots, issues: [.issues[] | {type, message}]}'; fi
```

From 1.7.0 an issue can also be `VALIDATION_FAILED`, the visitor's mistake handled and never
a failure. [debug-a-500.md](debug-a-500.md) describes it.

A trace is slow at 1000 ms by default (`peekaboot.tracing.slow-trace-threshold`,
`slow-trace-threshold-ms` before 1.7.0). A failing route's `latestErrorTraceId` reads the same
way; [debug-a-500.md](debug-a-500.md) covers its cause.

Read the traces of one route, newest first. The route must match the route list exactly, so use
`/**` for a path no controller maps. Set `STATUS=404` to narrow the list to one status. This is
how to find the trace of a POST or of a request on a deployment without sending it again:

```bash
BASE=${BASE:-http://localhost:8080}
ROUTE=${ROUTE:-/orders/{id}}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
TRACES=$(peekaboot_curl -G "$BASE/peekaboot/api/traces" --data-urlencode "route=$ROUTE" --data-urlencode 'limit=5' \
  ${STATUS:+--data-urlencode} ${STATUS:+"statusCode=$STATUS"})
if [ "$(jq '.traces | length' <<<"$TRACES")" = 0 ]; then echo "No trace of $ROUTE."
else jq '.traces[].summary | {traceId, startTime, status: .request.statusCode, outcome, issues: [.issues[].type]}' <<<"$TRACES"; fi
```
