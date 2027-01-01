# v0.1 scope

KPI Crash Test is a free, MIT-licensed open-source product for BI analysts and analytics engineers. The working tagline is “Break your metrics before your metrics break your business.”

## User workflow

1. Select an e-commerce metric and inspect its explicit business definition and grain.
2. Select a deterministic scenario and inspect input tables and expected values.
3. Edit DuckDB SQL and execute the scenario in the browser.
4. Inspect PASS, FAIL, ERROR or UNSUPPORTED, including expected and actual output, numerical difference, and the fixture that triggered the result.
5. Export a versioned, reproducible JSON test.

## Initial scenario library

Start with gross order revenue, completed order count, average order value and net revenue. Cover JOIN fan-out, duplicates, missing rows, NULL, partial payments, refunds, cancellations, empty inputs and division by zero. Begin with the JOIN fan-out case and expand towards approximately 30 reviewed scenarios.

## Design constraints

- Pure Dart scenario models and result validation with an explicit expected value and tolerance. Financial values retain decimal precision.
- Flutter Web UI and a local DuckDB-Wasm execution adapter. Evaluate browser-controlled worker lifetime, timeout, memory and data access before exposing arbitrary SQL.
- Every test has a reproducible fixture, business rule and engine version. Passing a finite suite only establishes the result for the tested inputs.
- English product UI, project documentation and examples. A public playground is planned at `kpi.chax.dev` once deployment and execution safeguards are verified.

## Deferred work

General query diff, automatic fixture generation, counterexample minimization, mutation testing, dbt integration, CLI, additional SQL dialects and optional AI explanation follow the initial release.
