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
JOIN fan-out: FAIL: expected 150.00, actual 250.00, delta 100.00
Reference:    PASS: expected 150.00, actual 150.00, delta 0.00
```

The native SQL execution and scalar comparison are verified. The package's web loader currently selects CDN bundles and caches worker bindings. Local asset configuration, cancellation, and network restrictions require further verification.
