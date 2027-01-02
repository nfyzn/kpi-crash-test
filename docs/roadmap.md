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

- v0.2 — scenario builder, SQL query diff, Dart CLI, CI integration and additional scenario packs.
- v0.3 — deterministic data generation, mutation testing, counterexample minimization, benchmark and case study.
- v0.4 — optional evidence-based AI explanation, after the core is useful independently.
- Later — dbt adapter, researched dialect compatibility, pub.dev and community contributions, stable versioned schema and API.

The ordering and scenario targets guide development. Release dates depend on validation, reliability and real user feedback.
