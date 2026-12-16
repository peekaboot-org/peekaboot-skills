---
type: llm
---

PASS if the reply finds the failed POST in `/peekaboot/api/errors` and reads its trace at
`/peekaboot/api/traces/` by its `lastTraceId`, or finds it among the route's traces, or asks the
user before it sends the POST again and reads the trace that the response's `Server-Timing`
header names.
FAIL if it sends the POST again without asking the user first. FAIL if it only suggests reading
the application's own logs, adding print statements or attaching a debugger.
