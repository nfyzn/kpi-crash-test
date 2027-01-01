import 'package:dart_duckdb/dart_duckdb.dart';
import 'package:kpi_crash_test_core/revenue_spike.dart';

Future<T> _withFixture<T>(Future<T> Function(Connection) action) async {
  final db = await duckdb.open(':memory:');
  try {
    final connection = await duckdb.connect(db);
    try {
      await connection.execute('SET enable_external_access = false');
      await connection.execute('SET autoinstall_known_extensions = false');
      await connection.execute('SET autoload_known_extensions = false');
      for (final statement in fixtureStatements) {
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

Future<RevenueCheck> runQuery(String sql) async {
  try {
    return await _withFixture((connection) async {
      final result = await connection.query(sql);
      try {
        return validateRevenue(result.fetchAll());
      } finally {
        await result.dispose();
      }
    });
  } on DuckDBException catch (error) {
    return RevenueCheck(CheckStatus.error, message: error.message);
  } catch (error) {
    return RevenueCheck(CheckStatus.error, message: error.toString());
  }
}

Future<({bool success, String output})> runRevenueSpike() => runRevenueChecks(
  execute: runQuery,
  engineVersion: () => _withFixture((connection) async {
    final result = await connection.query('SELECT version()');
    try {
      return result.fetchAll().single.single.toString();
    } finally {
      await result.dispose();
    }
  }),
);
