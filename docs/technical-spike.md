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

## Native execution on Windows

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

## Browser execution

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

The shared Dart and DuckDB execution approach is viable for the first scenario. The production browser adapter decision remains open until the control and version checks are completed.
