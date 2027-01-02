import 'dart:convert';

enum CheckStatus { pass, fail, error, unsupported }

/// Exact base-10 value, serialized as a string to preserve decimal precision.
class DecimalValue {
  DecimalValue._(this.units, this.scale);
  final BigInt units;
  final int scale;

  static DecimalValue parse(String text) {
    final match = RegExp(r'^(-?)([0-9]+)(?:\.([0-9]+))?$').firstMatch(text);
    if (match == null) throw FormatException('Invalid decimal: $text');
    final fraction = match.group(3) ?? '';
    if (match.group(2)!.replaceFirst(RegExp(r'^0+'), '').length +
            fraction.length >
        38) {
      throw const FormatException('Decimal exceeds 38 digits');
    }
    return DecimalValue._(
      BigInt.parse('${match.group(1)}${match.group(2)}$fraction'),
      fraction.length,
    );
  }

  BigInt _atScale(int target) => units * BigInt.from(10).pow(target - scale);

  DecimalValue difference(DecimalValue other) {
    final target = scale > other.scale ? scale : other.scale;
    return DecimalValue._(_atScale(target) - other._atScale(target), target);
  }

  bool within(DecimalValue expected, DecimalValue tolerance) {
    final delta = difference(expected);
    final target = delta.scale > tolerance.scale
        ? delta.scale
        : tolerance.scale;
    return delta._atScale(target).abs() <= tolerance._atScale(target);
  }

  DecimalValue normalized({int minimumScale = 0}) {
    var current = units;
    var currentScale = scale;
    while (currentScale > minimumScale &&
        current.remainder(BigInt.from(10)) == BigInt.zero) {
      current ~/= BigInt.from(10);
      currentScale--;
    }
    if (currentScale < minimumScale) {
      current *= BigInt.from(10).pow(minimumScale - currentScale);
      currentScale = minimumScale;
    }
    return DecimalValue._(current, currentScale);
  }

  @override
  String toString() {
    final digits = units.abs().toString().padLeft(scale + 1, '0');
    final sign = units.isNegative ? '-' : '';
    if (scale == 0) return '$sign$digits';
    final split = digits.length - scale;
    return '$sign${digits.substring(0, split)}.${digits.substring(split)}';
  }
}

class MetricDefinition {
  const MetricDefinition({
    required this.id,
    required this.definition,
    required this.grain,
  });
  final String id;
  final String definition;
  final String grain;
}

class MetricScenario {
  MetricScenario._({
    required this.source,
    required this.id,
    required this.metric,
    required this.fixtureStatements,
    required this.expected,
    required this.tolerance,
  });

  final String id;
  final MetricDefinition metric;
  final String source;
  final List<String> fixtureStatements;
  final DecimalValue? expected;
  final DecimalValue tolerance;

  factory MetricScenario.fromJson(String source) {
    final json = jsonDecode(source);
    if (json is! Map<String, dynamic> || json['schema_version'] != 1) {
      throw const FormatException('Unsupported scenario schema_version');
    }
    final id = _requiredString(json, 'id');
    final metric = _object(json['metric'], 'metric');
    final expectation = _object(json['expected'], 'expected');
    if (!expectation.containsKey('value')) {
      throw const FormatException('Missing expected.value');
    }
    final rawExpected = expectation['value'];
    final expected = rawExpected == null
        ? null
        : DecimalValue.parse(_requiredString(expectation, 'value'));
    final tolerance = DecimalValue.parse(
      _requiredString(expectation, 'tolerance'),
    );
    if (tolerance.units.isNegative) {
      throw const FormatException('Tolerance must be non-negative');
    }
    final tables = json['tables'];
    if (tables is! List || tables.isEmpty) {
      throw const FormatException('Expected at least one fixture table');
    }
    final statements = <String>[];
    final names = <String>{};
    for (final item in tables) {
      final table = _object(item, 'table');
      final name = _requiredString(table, 'name');
      if (!names.add(name.toLowerCase()))
        throw FormatException('Duplicate table: $name');
      final columns = table['columns'];
      final rows = table['rows'];
      if (columns is! List || columns.isEmpty || rows is! List) {
        throw const FormatException('Invalid table columns or rows');
      }
      final definitions = <String>[];
      final types = <String>[];
      final columnNames = <String>{};
      for (final item in columns) {
        final column = _object(item, 'column');
        final name = _requiredString(column, 'name');
        final type = _requiredString(column, 'type').toUpperCase();
        if (!columnNames.add(name.toLowerCase()))
          throw FormatException('Duplicate column: $name');
        _validateType(type);
        types.add(type);
        definitions.add('${_identifier(name)} $type');
      }
      statements.add(
        'CREATE TABLE ${_identifier(name)} (${definitions.join(', ')})',
      );
      for (final row in rows) {
        if (row is! List || row.length != types.length) {
          throw FormatException('Invalid row width in $name');
        }
        final values = [
          for (var i = 0; i < types.length; i++) _literal(row[i], types[i]),
        ];
        statements.add(
          'INSERT INTO ${_identifier(name)} VALUES (${values.join(', ')})',
        );
      }
    }
    return MetricScenario._(
      source: source,
      id: id,
      metric: MetricDefinition(
        id: _requiredString(metric, 'id'),
        definition: _requiredString(metric, 'definition'),
        grain: _requiredString(metric, 'grain'),
      ),
      fixtureStatements: List.unmodifiable(statements),
      expected: expected,
      tolerance: tolerance,
    );
  }
}

Map<String, dynamic> _object(Object? value, String name) {
  if (value is! Map<String, dynamic>)
    throw FormatException('Expected object: $name');
  return value;
}

String _requiredString(Map<String, dynamic> object, String key) {
  final value = object[key];
  if (value is! String || value.trim().isEmpty)
    throw FormatException('Missing or invalid $key');
  return value;
}

String _identifier(String value) {
  if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(value)) {
    throw FormatException('Invalid SQL identifier: $value');
  }
  return '"$value"';
}

void _validateType(String type) {
  if (['INTEGER', 'VARCHAR', 'BOOLEAN'].contains(type)) return;
  final match = RegExp(r'^DECIMAL\(([0-9]+),\s*([0-9]+)\)$').firstMatch(type);
  if (match != null) {
    final precision = int.parse(match.group(1)!);
    final scale = int.parse(match.group(2)!);
    if (precision >= 1 && precision <= 38 && scale <= precision) return;
  }
  throw FormatException('Unsupported fixture type: $type');
}

String _literal(Object? value, String type) {
  if (value == null) return 'NULL';
  if (type == 'VARCHAR' && value is String)
    return "'${value.replaceAll("'", "''")}'";
  if (type == 'BOOLEAN' && value is bool) return value ? 'TRUE' : 'FALSE';
  if (type == 'INTEGER' &&
      value is int &&
      value >= -2147483648 &&
      value <= 2147483647) {
    return value.toString();
  }
  if (type.startsWith('DECIMAL') && value is String) {
    final decimal = DecimalValue.parse(value);
    final match = RegExp(
      r'^DECIMAL\(([0-9]+),\s*([0-9]+)\)$',
    ).firstMatch(type)!;
    final precision = int.parse(match.group(1)!);
    final scale = int.parse(match.group(2)!);
    if (decimal.scale <= scale &&
        decimal._atScale(scale).abs() < BigInt.from(10).pow(precision)) {
      return decimal.toString();
    }
  }
  throw FormatException('Invalid fixture value for $type: $value');
}

class MetricReport {
  const MetricReport({
    required this.scenario,
    required this.status,
    this.actual,
    this.message,
  });

  final MetricScenario scenario;
  final CheckStatus status;
  final DecimalValue? actual;
  final String? message;
  DecimalValue? get delta => actual == null || scenario.expected == null
      ? null
      : actual!.difference(scenario.expected!);

  Map<String, Object?> toJson({String? query, String? engineVersion}) => {
    'schema_version': 1,
    'scenario_id': scenario.id,
    'metric_id': scenario.metric.id,
    'scenario': jsonDecode(scenario.source),
    if (query != null) 'query': query,
    if (engineVersion != null) 'engine_version': engineVersion,
    'status': status.name,
    'expected': scenario.expected?.toString(),
    'actual': actual?.toString(),
    'tolerance': scenario.tolerance.toString(),
    'delta': delta?.toString(),
    if (message != null) 'message': message,
  };

  @override
  String toString() =>
      '${status.name.toUpperCase()}: expected '
      '${scenario.expected ?? 'NULL'}, actual ${actual ?? 'NULL'}'
      '${delta == null ? '' : ', delta $delta'}'
      '${message == null ? '' : ' ($message)'}';
}

MetricReport validateMetric(MetricScenario scenario, List<List<Object?>> rows) {
  if (rows.length != 1 || rows.single.length != 1) {
    return MetricReport(
      scenario: scenario,
      status: CheckStatus.error,
      message: 'Expected one scalar',
    );
  }
  final value = rows.single.single;
  if (value == null) {
    return MetricReport(
      scenario: scenario,
      status: scenario.expected == null ? CheckStatus.pass : CheckStatus.fail,
    );
  }
  try {
    final expected = scenario.expected;
    final actual = DecimalValue.parse(
      value.toString(),
    ).normalized(minimumScale: expected?.scale ?? 0);
    final status =
        expected != null && actual.within(expected, scenario.tolerance)
        ? CheckStatus.pass
        : CheckStatus.fail;
    return MetricReport(scenario: scenario, status: status, actual: actual);
  } on FormatException catch (error) {
    return MetricReport(
      scenario: scenario,
      status: CheckStatus.error,
      message: error.message,
    );
  }
}
