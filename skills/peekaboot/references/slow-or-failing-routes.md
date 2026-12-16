# Find slow or failing routes

The route list sums up requests, failures and latency per route over the traces Peekaboot
holds. The slowest first:

```bash
BASE=${BASE:-http://localhost:8080}
peekaboot_curl() { curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$@"; }
peekaboot_curl "$BASE/peekaboot/api/routes" \
  | jq '.routes | sort_by(-.p95Ms) | .[:5] | map({method, route, count, errorCount, p95Ms, latestSlowTraceId, latestErrorTraceId})'
```

`[]` means no request has been traced yet. Sort by `-.errorCount` to put the failing routes
first.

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

From 1.7.0 an issue can also be `VALIDATION_FAILED` with severity `info` and unit `errors`. It marks
a form submit that failed validation without throwing an exception. The issue sits on the handler
span, whose `peekaboot.validation.objects`, `.error-count`, `.fields` and `.codes` tags name the
objects, the number of errors, the fields and the error codes. It is the visitor's mistake handled,
never a failure, so don't count it as one.

A trace is slow at 1000 ms by default (`peekaboot.tracing.slow-trace-threshold`,
`slow-trace-threshold-ms` before 1.7.0). A failing route's `latestErrorTraceId` reads the same
way; [debug-a-500.md](debug-a-500.md) covers its cause.
