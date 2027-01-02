import 'dart:async';

import 'package:kpi_crash_test_core/revenue_spike.dart';

import 'browser_query.dart';

const slowQuery = '''
SELECT sum(sin(i * j + 1))
FROM range(100000) a(i) CROSS JOIN range(100000) b(j)
''';

Future<({bool success, String output})> runWorkerSpike(
  String origin,
  MetricScenario scenario,
) async {
  final revenue = await runRevenueChecks(
    execute: (sql) => runBrowserRevenueQuery(scenario, sql),
    engineVersion: () async => (await BrowserQuery(
      scenario,
    ).run('SELECT version()')).single.single.toString(),
    probeUrl: '$origin/spike-probe.csv',
  );
  final output = [revenue.output];
  var success = revenue.success;

  final cancelledQuery = BrowserQuery(scenario);
  Timer? cancellation;
  final cancellationTime = Stopwatch();
  try {
    await cancelledQuery.run(
      slowQuery,
      onQueryStarted: () {
        cancellationTime.start();
        cancellation = Timer(
          const Duration(milliseconds: 50),
          cancelledQuery.cancel,
        );
      },
    );
    output.add('Cancellation: unexpected completion');
    success = false;
  } on QueryCancelled {
    output.add('Cancellation: ${cancellationTime.elapsedMilliseconds} ms');
    success = success && cancellationTime.elapsedMilliseconds < 1000;
  } catch (error) {
    output.add('Cancellation: unexpected error: $error');
    success = false;
  } finally {
    cancellation?.cancel();
  }

  final timeoutTime = Stopwatch();
  try {
    await BrowserQuery(scenario).run(
      slowQuery,
      timeout: const Duration(milliseconds: 100),
      onQueryStarted: timeoutTime.start,
    );
    output.add('Timeout: unexpected completion');
    success = false;
  } on TimeoutException {
    output.add('Timeout: ${timeoutTime.elapsedMilliseconds} ms');
    success =
        success &&
        timeoutTime.isRunning &&
        timeoutTime.elapsedMilliseconds < 1000;
  } catch (error) {
    output.add('Timeout: unexpected error: $error');
    success = false;
  }

  final recovery = await runBrowserRevenueQuery(scenario, referenceQuery);
  output.add('Recovery: $recovery');
  success = success && recovery.status == CheckStatus.pass;

  final controls = [
    (
      'Re-enable external access',
      'SET enable_external_access = true',
      'configuration has been locked',
    ),
    (
      'Raise memory limit',
      "SET memory_limit = '1GB'",
      'configuration has been locked',
    ),
    (
      'Attach remote database',
      "ATTACH '$origin/spike-probe.csv' AS external_db",
      'file system operations are disabled',
    ),
    (
      'Load extension',
      'LOAD httpfs',
      'Loading external extensions is disabled',
    ),
    (
      'Write file',
      "COPY (SELECT 1) TO 'spike-write.csv'",
      'file system operations are disabled',
    ),
  ];
  for (final (label, sql, expectedMessage) in controls) {
    try {
      await BrowserQuery(scenario).run(sql);
      output.add('$label: unexpected completion');
      success = false;
    } catch (error) {
      output.add('$label: blocked ($error)');
      if (!error.toString().contains(expectedMessage)) success = false;
    }
  }

  try {
    final memory = await BrowserQuery(
      scenario,
    ).run("SELECT current_setting('memory_limit')");
    final limit = memory.single.single;
    output.add('Configured memory limit: $limit');
    success = success && limit == '122.0 MiB';
  } catch (error) {
    output.add('Memory limit check: $error');
    success = false;
  }
  return (success: success, output: output.join('\n'));
}
