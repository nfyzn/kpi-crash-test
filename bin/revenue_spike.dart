import 'package:dart_duckdb/dart_duckdb.dart';
import 'package:kpi_crash_test/revenue_spike.dart';

Future<RevenueCheck> runQuery(String sql) async {
  final db = await duckdb.open(':memory:');
  try {
    final connection = await duckdb.connect(db);
    try {
      for (final statement in fixtureStatements) {
        await connection.execute(statement);
      }
      final result = await connection.query(sql);
      return validateRevenue(result.fetchAll());
    } finally {
      await connection.dispose();
    }
  } finally {
    await db.dispose();
  }
}

Future<void> main(List<String> arguments) async {
  final failing = await runQuery(failingQuery);
  final reference = await runQuery(referenceQuery);
  print('JOIN fan-out: $failing');
  print('Reference:    $reference');
  if (failing.status != CheckStatus.fail ||
      failing.actualCents != 25000 ||
      reference.status != CheckStatus.pass ||
      reference.actualCents != 15000) {
    throw StateError('Unexpected spike results');
  }
}
