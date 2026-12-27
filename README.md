# blood-webhook-poc

A Blood 0.0.23 proof of concept for a webhook queue. It shows model checking, typed effects, a custom database service, and an HTTP + SQLite server with graceful shutdown.

## What this demonstrates

- **`verify` model checking.** `model.blood` is a queue state machine with two idempotency keys, one worker, and a retry limit. Tests in `model_tests.blood` prove the safe queue never delivers twice, keeps retries bounded, and marks an event dead only at the limit. The `dedupe: false` variant is deliberately buggy: `verify` finds the shortest 6-step double-delivery counterexample.
- **Typed effects.** Store code declares `needs { std.sys.Clock }` (and filesystem access). Tests `provide` `std.sys.Clock` and `std.sys.MemFs` so time and disk stay under test control.
- **Custom `Db` service and layer.** `main.blood` defines a `Db` service. The `SqliteDb` layer holds the SQLite connection behind a mutex and serves every request.
- **HTTP + SQLite webhook server.** The `http` and `bsqlite` packages expose `/health`, `POST /webhooks`, `GET /webhooks`, and `POST /webhooks/process`. `http.serve_on_signals` drains in-flight requests on SIGTERM/SIGINT, then the database closes cleanly.

## File map

| File | Role |
| --- | --- |
| `model.blood` | Queue state machine checked by `verify` |
| `model_tests.blood` | Safe-queue proof and buggy-queue counterexample |
| `store.blood` | SQLite-backed webhook queue |
| `store_tests.blood` | Store tests using clock and in-memory filesystem effects |
| `main.blood` | HTTP server, `Db` service, and `SqliteDb` layer |
| `demo.sh` | End-to-end curl demo, including a restart to show SQLite persistence |

## How to run

Requires Blood 0.0.23 and Clang 16+ on Linux or Apple Silicon macOS.

On a fresh checkout, fetch the locked packages once:

```sh
blood pkg fetch
```

Then:

```sh
blood check
blood lint
blood test --show-output
blood build
sh demo.sh
```

`blood test --show-output` prints the model-check traces, including the double-delivery counterexample. `demo.sh` builds the binary, starts the server on `http://127.0.0.1:8787`, drives it with curl, and restarts it to confirm queued webhooks survive in `webhooks.db`.
