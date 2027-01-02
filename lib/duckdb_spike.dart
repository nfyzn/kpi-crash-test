import 'dart:io';
import 'package:dart_duckdb/dart_duckdb.dart';
import 'package:kpi_crash_test_core/revenue_spike.dart';

Future<T> _withFixture<T>(
  MetricScenario scenario,
  Future<T> Function(Connection) action,
) async {
  final db = await duckdb.open(':memory:');
  try {
    final connection = await duckdb.connect(db);
    try {
      await connection.execute('SET enable_external_access = false');
      await connection.execute('SET autoinstall_known_extensions = false');
      await connection.execute('SET autoload_known_extensions = false');
      for (final statement in scenario.fixtureStatements) {
        await connection.execute(statement);
      }
      return await action(connection);
    } finally {
      await connection.dispose();
    }
  } finally {
    await db.dispose();
  }
}

Future<MetricReport> runQuery(MetricScenario scenario, String sql) async {
  try {
    return await _withFixture(scenario, (connection) async {
      final result = await connection.query(sql);
      try {
        return validateMetric(scenario, result.fetchAll());
      } finally {
        await result.dispose();
      }
    });
  } on DuckDBException catch (error) {
    return MetricReport(
      scenario: scenario,
      status: CheckStatus.error,
      message: error.message,
    );
  } catch (error) {
    return MetricReport(
      scenario: scenario,
      status: CheckStatus.error,
      message: error.toString(),
    );
  }
}

Future<({bool success, String output})> runRevenueSpike() async {
  final scenario = MetricScenario.fromJson(
    await File(
      'packages/core/lib/scenarios/revenue_duplicate_payments.json',
    ).readAsString(),
  );
  return runRevenueChecks(
    execute: (sql) => runQuery(scenario, sql),
    engineVersion: () => _withFixture(scenario, (connection) async {
      final result = await connection.query('SELECT version()');
      try {
        return result.fetchAll().single.single.toString();
      } finally {
        await result.dispose();
      }
    }),
  );
}
