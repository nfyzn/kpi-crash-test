# KPI Crash Test

Unit testing for business metrics.

Break your metrics before your metrics break your business.

KPI Crash Test is an early-stage open-source project for checking business metric SQL against deterministic, reproducible scenarios. Each check uses an explicit business rule and expected result.

## Development status

The first technical spike executes an e-commerce revenue scenario on native Dart and Flutter Web with DuckDB 1.4.3. Both detect the incorrect revenue of 250.00 against an expected 150.00. The browser uses a disposable DuckDB worker for every check, with cancellation and timeout verification in Chrome.

The shared Core Engine loads versioned JSON fixtures, compares exact decimal results and emits reproducible JSON reports. The [SQL Playground](docs/playground.md) adds an interactive editor, scenario selection and JSON export. See the [roadmap](docs/roadmap.md) for upcoming milestones. See [the Core Engine format](docs/core-engine.md), [the spike results](docs/technical-spike.md) and [the v0.1 scope](docs/mvp.md).
