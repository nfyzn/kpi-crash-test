# Core Engine v0.1

The dependency-free Dart package in `packages/core` loads a versioned metric scenario, generates DuckDB fixture statements and validates a single scalar result against an explicit expected value.

## Scenario format

The first fixture is [revenue_duplicate_payments.json](../packages/core/lib/scenarios/revenue_duplicate_payments.json).

- `schema_version`: currently 1.
- `id`: stable scenario identifier.
- `metric`: identifier, business definition and grain.
- `tables`: typed columns and positional rows, with deterministic fixture values. Supported fixture types are INTEGER, DECIMAL(p,s), VARCHAR and BOOLEAN.
- `expected`: value as a decimal string or explicit null, and non-negative absolute tolerance as a decimal string.

Numeric comparisons use exact decimal arithmetic with BigInt. The fixture generator validates identifiers, types and scalar values. Decimal precision is bounded to 38 digits. The v0.1 validator expects exactly one row and one column.

## Crash report

The report records the scenario, expected and actual values, tolerance, status and signed delta. The smoke-test report also embeds SQL and DuckDB version.

Expected null matches actual null. A null result against a numeric expectation fails. Missing or multiple rows or columns and invalid numeric values produce ERROR. SQL errors are recorded by the adapters independently from failed scenarios. Values are normalized to preserve at least the scale of the expected result.

The JSON fixture is shared by the Windows runner and Flutter Web. The first demonstration prints a reproduction JSON report containing the entire fixture and the failing SQL. The browser test checks its expected, actual, delta, status and engine version.

## Current boundary

The prototype supports a numeric scalar or NULL result. Arbitrary grouped result sets, automatic data generation, general SQL input, schema editing and report download are planned separately. The browser retains the fixed trusted query suite and worker controls from the technical spike.

