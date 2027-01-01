import 'package:kpi_crash_test/duckdb_spike.dart';

Future<void> main() async {
  final outcome = await runRevenueSpike();
  print(outcome.output);
  if (!outcome.success) throw StateError('Unexpected spike results');
}
