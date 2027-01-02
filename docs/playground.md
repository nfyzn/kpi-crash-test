# SQL Playground

The local Flutter Web preview accepts one read query at a time. Choose a synthetic scenario, inspect the business rule and fixture rows, run SQL, and review the expected value, actual value, signed difference and tolerance. The report can be copied or downloaded as JSON, including the query, input fixture and observed engine version.

The workspace uses independently scrollable description/schema, SQL editor and result panels. Drag either divider to resize the desktop layout continuously. Double-click the divider to reset it, or focus it and use the arrow keys. Scenario selection uses an anchored menu and next/previous buttons; pane sizes and the SQL query survive scenario changes. On narrow screens, switch between the Test case, Editor and Results tabs. Ctrl+Enter or Cmd+Enter runs the query. The code editor uses syntax highlighting, line numbers and locally bundled IBM Plex Mono ([SIL Open Font License](../apps/web/assets/fonts/OFL.txt)).

## Run locally

From `apps/web`:

```powershell
npm ci
npm run build:duckdb
flutter run -d chrome
```

For a built release preview, serve only the Web build directory on loopback with `python -m http.server 8765 --bind 127.0.0.1 --directory build/web`.

The initial catalogue has two gross revenue scenarios. Duplicate payments exposes JOIN fan-out (250.00 instead of 150.00). Missing payment exposes an INNER JOIN exclusion (150.00 instead of 175.00). The reference query passes both.

## Verify

```powershell
flutter build web --no-web-resources-cdn
npm run test:spike
```

Observed verification: eight Dart tests, both scenarios, custom SQL, PASS/FAIL, unsupported multi-statement input, cancellation, JSON download and closed workers passed in Chrome.

The default route opens the Playground. The previous technical smoke suite remains available at `/?spike=1` for regression testing.

The editor's SQL restriction is a conservative input constraint. Every query uses a disposable worker and locked DuckDB configuration, with a two-second query timeout. Public deployment requires the separate verification of browser-enforced network controls, hostile-query tests and resource bounds.
