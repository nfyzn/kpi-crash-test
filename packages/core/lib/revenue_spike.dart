enum CheckStatus { pass, fail, error }

const expectedRevenueCents = 15000;
const toleranceCents = 1;

const fixtureStatements = [
  'CREATE TABLE orders (order_id INTEGER PRIMARY KEY, amount DECIMAL(12, 2))',
  'CREATE TABLE payments (payment_id INTEGER PRIMARY KEY, '
      'order_id INTEGER, amount DECIMAL(12, 2))',
  'INSERT INTO orders VALUES (1, 100.00), (2, 50.00)',
  'INSERT INTO payments VALUES (1, 1, 60.00), (2, 1, 40.00), (3, 2, 50.00)',
];

const failingQuery = '''
SELECT SUM(o.amount) AS gross_revenue
FROM orders o
JOIN payments p ON o.order_id = p.order_id
''';

const referenceQuery = 'SELECT SUM(amount) AS gross_revenue FROM orders';

class RevenueCheck {
  const RevenueCheck(this.status, {this.actualCents, this.message});

  final CheckStatus status;
  final int? actualCents;
  final String? message;

  int? get deltaCents =>
      actualCents == null ? null : actualCents! - expectedRevenueCents;

  @override
  String toString() {
    final actual = actualCents;
    if (actual == null) return '${status.name.toUpperCase()}: $message';
    return '${status.name.toUpperCase()}: expected '
        '${formatMoney(expectedRevenueCents)}, actual ${formatMoney(actual)}, '
        'delta ${formatMoney(deltaCents!)}';
  }
}

RevenueCheck validateRevenue(List<List<Object?>> rows) {
  if (rows.length != 1 || rows.single.length != 1) {
    return const RevenueCheck(
      CheckStatus.error,
      message: 'Expected one scalar',
    );
  }
  final value = rows.single.single;
  if (value == null) {
    return const RevenueCheck(
      CheckStatus.fail,
      message: 'Expected 150.00, got NULL',
    );
  }
  final cents = parseMoney(value.toString());
  if (cents == null) {
    return const RevenueCheck(
      CheckStatus.error,
      message: 'Invalid decimal value',
    );
  }
  final status = (cents - expectedRevenueCents).abs() <= toleranceCents
      ? CheckStatus.pass
      : CheckStatus.fail;
  return RevenueCheck(status, actualCents: cents);
}

int? parseMoney(String value) {
  final match = RegExp(r'^(-?)([0-9]+)(?:\.([0-9]{1,2}))?$').firstMatch(value);
  if (match == null) return null;
  final whole = int.tryParse(match.group(2)!);
  if (whole == null || whole > 9999999999) return null;
  final fraction = int.parse((match.group(3) ?? '').padRight(2, '0'));
  final cents = whole * 100 + fraction;
  return match.group(1) == '-' ? -cents : cents;
}

String formatMoney(int cents) {
  final sign = cents < 0 ? '-' : '';
  final magnitude = cents.abs();
  return '$sign${magnitude ~/ 100}.${(magnitude % 100).toString().padLeft(2, '0')}';
}

Future<({bool success, String output})> runRevenueChecks({
  required Future<RevenueCheck> Function(String) execute,
  required Future<String> Function() engineVersion,
  String? probeUrl,
}) async {
  final cases = [
    ('JOIN fan-out', failingQuery, CheckStatus.fail, 25000, null),
    ('Reference', referenceQuery, CheckStatus.pass, 15000, null),
    ('NULL', 'SELECT NULL::DECIMAL(12, 2)', CheckStatus.fail, null, null),
    (
      'Negative decimal',
      'SELECT -10.25::DECIMAL(12, 2)',
      CheckStatus.fail,
      -1025,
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
    ('Repeat', referenceQuery, CheckStatus.pass, 15000, null),
  ];
  final output = <String>[];
  try {
    output.add('DuckDB ${await engineVersion()}');
  } catch (error) {
    return (success: false, output: 'Engine initialization failed: $error');
  }
  var success = true;
  for (final (label, query, expectedStatus, expectedValue, expectedMessage)
      in cases) {
    final actual = await execute(query);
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
