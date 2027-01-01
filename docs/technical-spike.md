# Technical spike

## Objective

Evaluate a shared Dart validator with native DuckDB and DuckDB-Wasm before selecting the browser execution adapter.

## First scenario

Gross order revenue includes each order exactly once, regardless of payment count. Two orders have amounts of 100.00 and 50.00. The first order has two payments of 60.00 and 40.00. The second order has one payment of 50.00.

A query that joins orders to payments before summing order amounts returns 250.00 instead of 150.00. The expected value comes from the business rule. The correct result is 150.00 and the failure delta is +100.00.

## Acceptance criteria

- Run both queries against fresh in-memory databases on native Dart and Flutter Web.
- Use one pure Dart validator for both adapters.
- Preserve decimal values and NULL, identify invalid shapes, and report SQL errors separately from metric failures.
- Verify cancellation, timeout, recovery, isolation, and external access controls before allowing arbitrary SQL in a public playground.
- Record dependency and engine versions, commands, results, and limitations.

The native spike runs trusted fixture SQL. A passing scenario establishes only that its tested input matched the expected result.

## Dependencies

Evaluate [`dart_duckdb`](https://pub.dev/packages/dart_duckdb) 1.4.4 first. Its documentation describes both native and WebAssembly support. If the web implementation lacks the required controls, evaluate a small Dart interop adapter around the official DuckDB-Wasm library.

## Initial native execution on Windows

The package's Windows build configuration targets DuckDB 1.4.2. Download its official [Windows x64 library](https://github.com/duckdb/duckdb/releases/download/v1.4.2/libduckdb-windows-amd64.zip), extract it to `.dart_tool/duckdb`, and add the directory to the process PATH.

```powershell
dart pub get
$env:PATH = "$PWD\.dart_tool\duckdb;$env:PATH"
dart run bin/revenue_spike.dart
```

Observed with Dart 3.13.7, `dart_duckdb` 1.4.4 and DuckDB 1.4.2:

```text
DuckDB v1.4.2
JOIN fan-out: FAIL: expected 150.00, actual 250.00, delta 100.00
Reference: PASS: expected 150.00, actual 150.00, delta 0.00
NULL: FAIL: Expected 150.00, got NULL
Invalid SQL: ERROR: Parser Error: syntax error at or near "SELEC"
Shape: ERROR: Expected one scalar
Repeat: PASS: expected 150.00, actual 150.00, delta 0.00
```

## Initial browser execution

In `apps/web`, install the pinned npm dependencies, bundle local DuckDB assets and run the Flutter Web build with local renderer assets. The smoke test uses an installed Chrome browser and a temporary loopback HTTP server.

```powershell
npm ci
npm run build:duckdb
flutter build web --no-web-resources-cdn --no-wasm-dry-run
npm run test:spike
```

Observed with Flutter 3.47.8, `dart_duckdb` 1.4.4 and `@duckdb/duckdb-wasm` 1.29.1-dev222.0. The SQL engine reports DuckDB v1.3.0, so native and browser engine versions differ.

| Check | Native | Chrome |
| --- | --- | --- |
| JOIN fan-out | FAIL, 250.00 | FAIL, 250.00 |
| Reference SQL | PASS, 150.00 | PASS, 150.00 |
| NULL | FAIL | FAIL |
| Invalid SQL | Parser error | Parser error |
| Invalid shape | ERROR | ERROR |
| Repeated reference | PASS | PASS |
| Controlled remote CSV read | Pending | Permission error, zero endpoint requests |

The browser test passed with no observed external requests. It also checked that SQL could not access a controlled same-origin CSV endpoint after disabling external access and automatic extension installation and loading. This is one negative test, and it does not demonstrate general network isolation.

## Findings and follow-up

- The package's web loader selects CDN bundles by default. A spike-only bootstrap provides pinned same-origin bundle URLs. The exception-handling bundle produced correct SQL diagnostics in Chrome. Forcing the MVP bundle instead produced `_setThrew is not defined` on SQL errors.
- The native and browser adapters share all fixture definitions, SQL, validation and the smoke-test cases. Three unit tests for the Dart validator also pass.
- The Web database implementation caches a worker, has a no-op database disposal method, and races query results against cancellation without calling the engine interrupt in its normal query path. Consequently the package does not establish worker lifetime control or engine-level cancellation. Test a direct official DuckDB-Wasm adapter with worker termination and fresh workers, and align engine versions before selecting the production adapter.
- Timeout and memory bounds, cross-browser behavior, SQL mutation and extension access controls, and worker teardown remain open checks. Only fixed synthetic queries are exposed by the spike interface.

## Direct browser adapter spike

The follow-up replaces the Web-specific `dart_duckdb` implementation with the official DuckDB-Wasm JavaScript API, called from Dart via JS interop. `packages/core` now owns the shared fixtures, scalar validator and scenario runner without a database dependency. Native Dart continues to use `dart_duckdb`.

### Reproduction

For native Windows x64, download the official [DuckDB 1.4.3 library](https://github.com/duckdb/duckdb/releases/download/v1.4.3/libduckdb-windows-amd64.zip) and extract it to `.dart_tool/duckdb-1.4.3`. This is a separately verified version from the package's original 1.4.2 build configuration.

```powershell
dart pub get
$env:PATH = "$PWD\.dart_tool\duckdb-1.4.3;$env:PATH"
dart run bin/revenue_spike.dart
dart test
```

For Web, from `apps/web`:

```powershell
npm ci
npm run build:duckdb
flutter build web --no-web-resources-cdn
npm run test:spike
```

Native and Web `SELECT version()` report DuckDB v1.4.3. The Web package is `@duckdb/duckdb-wasm` 1.32.0 with Apache Arrow 17.0.0. Chrome uses the exception-handling Wasm bundle from the same origin. The build's Dart-to-Wasm dry run also succeeds.

### Observations

| Check | Result |
| --- | --- |
| JOIN fan-out / reference, decimal scale, NULL and negative decimal | Same outcomes on native and Web |
| Syntax and invalid shape | Distinct ERROR outcomes on both platforms |
| Long-running SQL cancellation | 50 ms observed, dedicated worker terminated |
| Long-running SQL timeout | 110 ms observed with a 100 ms deadline, dedicated worker terminated |
| Recovery | New worker returns the expected 150.00 |
| Worker lifetime | 18 of 18 DuckDB workers closed in headless Chrome |
| HTTP CSV access | Permission error, zero requests to the controlled endpoint |
| Remote ATTACH / extension LOAD / file COPY | Permission errors |
| External access and memory configuration changes | Blocked by locked configuration |
| Configured DuckDB memory limit | 128 MB (reported as 122.0 MiB) |

The normal query timeout is two seconds, with a separate fifteen-second initialization budget. This is measured in the Dart layer. A cancellation or deadline terminates the dedicated worker synchronously. A fresh worker is created for the next operation.

The selected approach is a direct Web adapter with a dependency-free Dart core and a thin JS bridge that owns engine initialization and Arrow scalar conversion. The browser spike still runs fixed synthetic SQL only. DuckDB's configured memory limit is not a hard bound on total browser memory, and the result-row cap applies after materialization. Additional work includes hostile multi-statement and extension tests, browser-enforced network policy, cross-browser verification, and the versioned scenario and result schema before opening the public editor.
