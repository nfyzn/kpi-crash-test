# KPI Crash Test

Unit testing for business metrics.

Break your metrics before your metrics break your business.

KPI Crash Test is an early-stage open-source project for checking business metric SQL against deterministic, reproducible scenarios. Each check uses an explicit business rule and expected result.

## Development status

The first technical spike executes an e-commerce revenue scenario on native Dart and Flutter Web. Both detect the incorrect revenue of 250.00 against an expected 150.00.

See [the spike results and reproduction steps](docs/technical-spike.md) and [the v0.1 scope](docs/mvp.md).
