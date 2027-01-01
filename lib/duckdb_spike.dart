import 'package:dart_duckdb/dart_duckdb.dart';
import 'package:kpi_crash_test/revenue_spike.dart';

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

Future<({bool success, String output})> runRevenueSpike({
  String? probeUrl,
}) async {
  final cases = [
    ('JOIN fan-out', failingQuery, CheckStatus.fail, 25000, null),
    ('Reference', referenceQuery, CheckStatus.pass, 15000, null),
    ('NULL', 'SELECT NULL::DECIMAL(12, 2)', CheckStatus.fail, null, null),
    ('Invalid SQL', 'SELEC invalid', CheckStatus.error, null, 'Parser Error'),
    (
      'Shape',
      'SELECT 150.00, 150.00',
      CheckStatus.error,
      null,
      'Expected one scalar',
    ),
    if (probeUrl != null)
      (
        'External read',
        "SELECT sum(amount) FROM read_csv_auto('${probeUrl.replaceAll("'", "''")}')",
        CheckStatus.error,
        null,
        'disabled by configuration',
      ),
    ('Repeat', referenceQuery, CheckStatus.pass, 15000, null),
  ];
  final output = <String>[];
  try {
    final version = await _withFixture((connection) async {
      final result = await connection.query('SELECT version()');
      try {
        return result.fetchAll().single.single;
      } finally {
        await result.dispose();
      }
    });
    output.add('DuckDB $version');
  } catch (error) {
    return (success: false, output: 'Engine initialization failed: $error');
  }
  var success = true;
  for (final (label, query, expectedStatus, expectedValue, expectedMessage)
      in cases) {
    final actual = await runQuery(query);
    output.add('$label: $actual');
    if (actual.status != expectedStatus ||
        actual.actualCents != expectedValue ||
        (expectedMessage != null &&
            actual.message?.contains(expectedMessage) != true)) {
      success = false;
    }
  }
  return (success: success, output: output.join('\n'));
}
