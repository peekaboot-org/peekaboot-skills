---
name: peekaboot
description: Debug a Spring Boot app that runs Peekaboot through its HTTP API. Use for a failing or slow request, a 500 or other error, a log search, or the app's health over time.
license: Apache-2.0
compatibility: Needs curl, jq and a Peekaboot version that serves GET /peekaboot/api.
---

# Peekaboot

Peekaboot runs inside a Spring Boot application and records its traces, logs and metrics. Its
HTTP API under `/peekaboot/api` answers with Peekaboot's own judgement, such as a trace's cause,
its issues and the routes that fail. Ask it before reading code or guessing.

First print the base URL your calls use:

```bash
echo "BASE=${BASE:-http://localhost:8080 (the default, BASE is not set)}"
```

Then check that the application runs Peekaboot. Either an `org.peekaboot` dependency is in the
build file of any module (`pom.xml`, `build.gradle`, `build.gradle.kts`) or in
`gradle/libs.versions.toml`, or, for an application that runs elsewhere, a
`GET <its URL>/peekaboot/api` answers. Without either, stop using this skill.

## Find the base URL

A `BASE` that is set is the application's URL, so use it. Otherwise find it: scheme, host and
port plus the context path, without `/peekaboot`. The port is `server.port`, 8080 when unset. The
context path is `server.servlet.context-path`, and `spring.mvc.servlet.path` adds to it. Look in
`application.yml`, `application.properties`, the profile files and the run configuration. When
present, the startup log's `Peekaboot Dashboard:` line gives the URL; `BASE` is that URL without
`/peekaboot/`. The line needs Peekaboot's lifecycle feature and INFO logging, so a missing line
does not mean Peekaboot is off. Ask the user when the application runs elsewhere or you cannot
tell.

Every call below takes its URL from `${BASE:-http://localhost:8080}`. Keep that form in the calls
you write yourself, except before a path from the index below. Where the default is wrong, start
each command with `export BASE=http://localhost:9090/shop;`, no trailing slash, because a shell may
not keep variables between commands. Your answer and its dashboard links name the base URL your calls used.

## Start here

```bash
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" | jq -r '.endpoints[] | "\(.path)  \(.purpose)"'
```

It lists every endpoint with one line on what it is for. Each path already starts with the
context path and servlet path, so put only scheme, host and port in front of it, never `BASE`.
`/peekaboot/api/openapi.json` describes every parameter, response and problem body. The `sqlStudio`
in `/peekaboot/api/features` is a dashboard tab outside this API, so never call its endpoints. A
connection error means nothing answers at `BASE`. A `404` most often means `BASE` lacks the
context path or servlet path. Otherwise Peekaboot is off there, or the application runs a
Peekaboot older than this API. A `403` on a local run means Peekaboot took the request for one from another
machine. That includes a different computer, a dev container's published port, a `BASE` with the
machine's name or LAN address in place of `localhost`, and a request a proxy relays. Call
`http://localhost:<port>` on the machine the application runs on, or go through an SSH tunnel to
that machine's `localhost`. Never change the application's Peekaboot settings to get past a
`403`. That opens Peekaboot to the network, so leave the choice to the user.

## Authentication

A local run needs no credentials. Where Peekaboot's guard is armed, the API answers `401` with
a problem body, and every request needs HTTP Basic credentials. Ask the user to export
`PEEKABOOT_USER` and `PEEKABOOT_PASSWORD` in the environment your shell inherits, so the
password never appears in a command or the transcript. Every block sends them only to
Peekaboot, never to the application's own endpoints.

- Username: `peekaboot.security.username`, else the build's artifact id plus `-admin`, else
  `spring.application.name` plus `-admin`, else `peekaboot-admin`. A derived name is lowercase, with
  `-` for a space or special character.
- Password: only the user supplies it. From 1.7.0 a deployment does not start without
  `peekaboot.security.password` or the environment variable `PEEKABOOT_SECURITY_PASSWORD`, so the
  user knows it. Peekaboot generates one only on a local run or in a test. It prints it once, in
  the `Peekaboot Security` block of the start that created it, and later starts print
  `Password: unchanged since <date>`. Before 1.7.0 a deployment could also generate one.

Never print a password, write it into a file, or repeat it in a reply. Where the application's
own Spring Security guards `/peekaboot/**` instead, send the credentials it expects.

On a deployment, never send the application a request to reproduce a failure without the
user's go. Read what Peekaboot already recorded.

## Masked values

`******` means Peekaboot masked a value. The value exists, and the API does not show it. Never
use it, retry for it, or report it as empty. It can sit inside a longer string, such as
`jdbc:postgresql://db/orders?password=******`. The log search matches the masked text, so
`q=******` finds the lines Peekaboot masked a value in.

## Refused parameters

An endpoint refuses a parameter it does not take with a `400` whose `detail` lists the ones it
does take. Read `detail` and correct the call. A typo never returns the unfiltered list.

A `curl: (22) The requested URL returned error: <status>` means the call answered a problem
body. Rerun that call as `curl -sS` without `-f`, keeping its `-u`, to read its `detail`. A
`curl: (47) Maximum (0) redirects followed` means something in front of Peekaboot redirected,
such as the application's own login, so send the credentials it expects.

## Recipes

Never explain a slow route or judge a cache from slow traces alone. Compare a slow and a fast trace
of that route first, as the slow-routes reference shows.

Each reference sets its own variables and says what an empty answer means. Run each block as
one command.

- A request fails, answers 4xx or 500: [references/debug-a-500.md](references/debug-a-500.md)
- Something is slow, you want to know whether a cache works, you need the routes that fail most, or a trace's span tree and its SQL: [references/slow-or-failing-routes.md](references/slow-or-failing-routes.md)
- The systems the app talks to, with calls, errors and p95 and the trace query behind each number: `GET /peekaboot/api/systems` (Peekaboot 1.8 and later). Each row's `traffic.traces` holds the query parameters for `/peekaboot/api/traces` that list the stored traces behind its numbers, and `traffic.failedTraces` those holding a failed call. The `system` filter of `/peekaboot/api/traces` takes a system's `name`.
- CPU, memory, pool or error rate over time, restarts and deployments, calls to the health endpoint: [references/health-over-time.md](references/health-over-time.md)
- Find log lines by level, text, logger, trace or whether a request or job wrote them: [references/log-search.md](references/log-search.md)
