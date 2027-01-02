# Roadmap

The project ships iteratively, with each milestone backed by real SQL executions and reproducible tests.

| Milestone | Scope | Done when |
| --- | --- | --- |
| Technical foundation | Dart, Flutter Web, DuckDB adapters, worker lifecycle | Matching native and browser results, cancellation and recovery checks |
| Core Engine | Versioned fixture format, decimal validation, reproducible JSON reports | Shared engine and passing unit and integration tests |
| SQL Playground | Scenario selection, SQL editor, input tables, run/cancel, result and report export | Users can reproduce an incorrect result and fix it with their own query |
| Scenario library | Expand e-commerce cases for revenue, order count, AOV and refunds, including NULL, duplicates, fan-out and date boundaries | Approximately 30 reviewed scenarios with explicit definitions and expected values, exercised by CI |
| Public execution controls | Browser-enforced network policy, extension and filesystem negative tests, limits, cross-browser tests | Documented controls and verified release gate for arbitrary SQL |
| v0.1 release | Landing page, interactive demo, documentation, CI and GitHub release | Working end-to-end demo at kpi.chax.dev after deployment approval and verification |

## After v0.1

- v0.2 — scenario builder, import of versioned JSON scenarios, local CSV and Parquet table import, SQL query diff, Dart CLI, CI integration and additional scenario packs.
- v0.3 — deterministic data generation, mutation testing, counterexample minimization, benchmark and case study.
- v0.4 — optional evidence-based AI explanation, after the core is useful independently.
- Later — dbt adapter, researched dialect compatibility, pub.dev and community contributions, stable versioned schema and API.

### Own data workflow

Add a second workflow alongside the catalog. A user imports local files as named tables, inspects inferred or edited schema, runs exploratory SQL with a tabular result, then defines a metric and its expected value or rule to save it as a reusable test. The browser should register bounded local file buffers directly with DuckDB-Wasm. The first targets are JSON scenario files, CSV and Parquet. Excel workbooks and larger datasets require separate compatibility and resource measurements. A downloadable report should record the input metadata and reproducible fixture or references, with explicit user choice before embedding their data.

The ordering and scenario targets guide development. Release dates depend on validation, reliability and real user feedback.
