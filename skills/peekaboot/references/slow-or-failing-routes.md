# Find slow or failing routes

The route list sums up requests, failures and latency per route over the traces Peekaboot
holds. The slowest first:

```bash
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api/routes" | jq '.routes | sort_by(-.p95Ms) | .[:5] | map({method, route, count, errorCount, p95Ms, latestSlowTraceId, latestErrorTraceId, issueCounts: (.issueCounts | with_entries(select(.value > 0)))})'
```

`[]` means no request has been traced yet. Sort by `-.errorCount` to put the failing routes
first. `issueCounts` lists the issue types and how many of the route's requests carry each, and
leaves out the types it has none of.

Read the latest slow trace of the slowest route that has one. Its `summary.hotspots` names the
spans that spent longest on their own work, and `summary.issues` every issue on its spans, such
as slow spans, slow queries and repeated queries:

```bash
T=$(curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api/routes" | jq -r '[.routes[] | select(.latestSlowTraceId)] | max_by(.p95Ms) | .latestSlowTraceId // empty')
if [ -z "$T" ]; then echo 'No route has a slow trace.'
else curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api/traces/$T" | jq '.summary | {durationMs, hotspots, issues: [.issues[] | {type, message}]}'; fi
```

Print that trace's span tree, one line per span, with the statement of a database span under
it. A span's `label` reads like `http GET /persons/{id}`, and `→ <system>` names the system the
span called, such as `orders-db` or `profile-service`. Peekaboot 1.7 and earlier send neither, so
the line then shows the span's `name`. Set `T` to another trace id to read that trace instead:

```bash
T=${T:-$(curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api/routes" | jq -r '[.routes[] | select(.latestSlowTraceId)] | max_by(.p95Ms) | .latestSlowTraceId // empty')}
if [ -z "$T" ]; then echo 'No trace to read. Set T to a trace id.'
else
  curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api/traces/$T" | jq -r '
    def show($depth): ("  " * $depth) as $pad
      | $pad + "\(.label // .name)"
        + (if .target then " → \(.target)" else "" end)
        + " \(.durationMs) ms, self \(.selfMs) ms"
        + (if .status == "ERROR" then ", ERROR" else "" end)
        + (if (.issues | length) > 0 then " [\([.issues[].type] | unique | join(","))]" else "" end)
        + " span \(.spanId)",
        (select(.statement) | $pad + "  SQL: \(.statement.text)"
          + ((.statement.parameters | length) + .statement.omittedParameterSets
             | if . > 0 then " (\(.) parameter set(s))" else "" end)
          + (if .statement.incomplete then ", incomplete" else "" end)),
        (.children[] | show($depth + 1));
    .data | (if .rootSpan then [.rootSpan] else .orphans end)[] | show(0)'
  echo "Dashboard: ${BASE:-http://localhost:8080}/peekaboot/#traces/$T/spans"
fi
```

Add `?span=<spanId>` to the dashboard link to open the trace on that span (Peekaboot 1.7.0 and
later), and give the user that link.

Before you say why a route is slow, or anything about a cache, compare its slowest and
its fastest trace, which the block prints per method and status. Set `ROUTE` as the route list prints
it:

```bash
ROUTE=${ROUTE:-"/orders/{id}"}
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} -G "${BASE:-http://localhost:8080}/peekaboot/api/traces" --data-urlencode "route=$ROUTE" --data-urlencode 'limit=10000' | jq 'def row: {traceId, startTime, durationMs, path: .request.path, hotspots}; [.traces[].summary | select(.complete)] | group_by([.request.method, .request.statusCode]) | map({method: .[0].request.method, status: .[0].request.statusCode, traces: length, slow: (max_by(.durationMs) | row), fast: (min_by(.durationMs) | row)}) | sort_by(-.traces)'
```

`[]` means the route has no finished trace. Print the span trees of a pair with the block above, `T`
set to each `traceId`, and explain the route by what differs. When `traces` is 1 or both took about
as long, these traces cannot tell whether a cache works, so claim nothing about it. On a local run,
repeat a GET that changes nothing with the same `path`, since another id stays cold, and compare
again. `path` starts with the context path, so put only scheme, host and port in front of it. It
leaves out the query string.

A JDBC `connection` span's `selfMs` is its wait for the pool plus the time after its last commit
or rollback. The work inside the transaction, apart from its statements, counts for the span that
held the connection, so that span carries the hotspot. This holds from 1.7.0. Before it, a `connection` span counted the
whole time it was held as its own.

An empty `parameters` list on a deployment means bind values are off there, not that the
statement had none. From 1.7.0 they are off on a deployment unless
`peekaboot.tracing.bind-parameters.enabled=true`.

From 1.8.0 `, incomplete` behind a statement, `incomplete: true` in the JSON, means a part of its SQL
is missing, so never call it the whole statement. A comment behind a value in `parameters` means the
value is not the plain literal the database got. `/* not a literal */` marks an object's text, such
as an array's, and an offset such as `/* UTC+00:00 */` a time in another zone than the JVM's. Quote
the value with its comment.

A `?` in `text` is a placeholder or a literal Peekaboot masked, never the value. From 1.7.0
every statement's literals read `?`.

From 1.7.0 an issue can also be `VALIDATION_FAILED`, the visitor's mistake handled and never
a failure. [debug-a-500.md](debug-a-500.md) describes it.

From 1.8.0 an issue can also be `CONNECTION_HELD`, a JDBC connection the request held while it sat
unused at a stretch, 100 ms by default (`peekaboot.tracing.held-connection-threshold`). No other
request could use it meanwhile. `callSpanIds` names the calls that ran in that stretch. An outside
call inside a `@Transactional` method is the usual cause, so move the call out of the transaction.
With `spring.jpa.open-in-view=true` a repository read keeps its connection until the request ends.

A trace is slow at 1000 ms by default (`peekaboot.tracing.slow-trace-threshold`,
`slow-trace-threshold-ms` before 1.7.0). A failing route's `latestErrorTraceId` reads the same
way; [debug-a-500.md](debug-a-500.md) covers its cause.

Read the traces of one route, newest first. The route must match the route list exactly, so use
`/**` for a path no controller maps. Set `STATUS=404` to narrow the list to one status. This is
how to find the trace of a POST or of a request on a deployment without sending it again:

```bash
ROUTE=${ROUTE:-"/orders/{id}"}
TRACES=$(curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} -G "${BASE:-http://localhost:8080}/peekaboot/api/traces" --data-urlencode "route=$ROUTE" --data-urlencode 'limit=5' ${STATUS:+--data-urlencode} ${STATUS:+"statusCode=$STATUS"})
if [ "$(jq '.traces | length' <<<"$TRACES")" = 0 ]; then echo "No trace of $ROUTE."
else jq '.traces[].summary | {traceId, startTime, status: .request.statusCode, outcome, issues: [.issues[].type]}' <<<"$TRACES"; fi
```
