import 'dart:convert';
import 'scenario.dart';
export 'scenario.dart';

const revenueScenarioAsset =
    'packages/kpi_crash_test_core/scenarios/revenue_duplicate_payments.json';

const failingQuery = '''
SELECT SUM(o.amount) AS gross_revenue
FROM orders o
JOIN payments p ON o.order_id = p.order_id
''';

const referenceQuery = 'SELECT SUM(amount) AS gross_revenue FROM orders';

Future<({bool success, String output})> runRevenueChecks({
  required Future<MetricReport> Function(String) execute,
  required Future<String> Function() engineVersion,
  String? probeUrl,
}) async {
  final cases = [
    ('JOIN fan-out', failingQuery, CheckStatus.fail, '250.00', null),
    ('Reference', referenceQuery, CheckStatus.pass, '150.00', null),
    ('NULL', 'SELECT NULL::DECIMAL(12, 2)', CheckStatus.fail, null, null),
    (
      'Negative decimal',
      'SELECT -10.25::DECIMAL(12, 2)',
      CheckStatus.fail,
      '-10.25',
      null,
    ),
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
    ('Repeat', referenceQuery, CheckStatus.pass, '150.00', null),
  ];
  final output = <String>[];
  late final String version;
  try {
    version = await engineVersion();
    output.add('DuckDB $version');
  } catch (error) {
    return (success: false, output: 'Engine initialization failed: $error');
  }
  var success = true;
  for (final (label, query, expectedStatus, expectedValue, expectedMessage)
      in cases) {
    final actual = await execute(query);
    output.add('$label: $actual');
    if (label == 'JOIN fan-out') {
      output.add(
        'Reproduction JSON: ${jsonEncode(actual.toJson(query: query, engineVersion: version))}',
      );
    }
    final matchesValue = expectedValue == null
        ? actual.actual == null
        : actual.actual?.difference(DecimalValue.parse(expectedValue)).units ==
              BigInt.zero;
    if (actual.status != expectedStatus ||
        !matchesValue ||
        (expectedMessage != null &&
            actual.message?.contains(expectedMessage) != true)) {
      success = false;
    }
  }
  return (success: success, output: output.join('\n'));
}
