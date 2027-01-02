import 'dart:convert';
import 'dart:io';
import 'package:kpi_crash_test_core/scenario.dart';
import 'package:test/test.dart';

void main() {
  final source = File(
    'packages/core/lib/scenarios/revenue_duplicate_payments.json',
  ).readAsStringSync();
  final scenario = MetricScenario.fromJson(source);

  test('detects an inflated revenue result and exports a report', () {
    final result = validateMetric(scenario, [
      ['250.00'],
    ]);
    expect(result.status, CheckStatus.fail);
    expect(result.delta.toString(), '100.00');
    expect(
      result.toJson(),
      containsPair('scenario_id', 'revenue_duplicate_payments'),
    );
    expect(result.toJson(), containsPair('actual', '250.00'));
    final report = validateMetric(scenario, [
      ['250'],
    ]).toJson(query: 'SELECT 250', engineVersion: 'v1.4.3');
    expect(report, containsPair('actual', '250.00'));
    expect(report, containsPair('query', 'SELECT 250'));
    expect(report, containsPair('engine_version', 'v1.4.3'));
    expect(report['scenario'], jsonDecode(source));
  });

  test('accepts expected revenue and tolerance boundary', () {
    for (final value in ['150.00', '149.99', '150.01']) {
      expect(
        validateMetric(scenario, [
          [value],
        ]).status,
        CheckStatus.pass,
      );
    }
    expect(
      validateMetric(scenario, [
        ['150.02'],
      ]).status,
      CheckStatus.fail,
    );
  });

  test('distinguishes NULL and invalid scalar shapes', () {
    expect(
      validateMetric(scenario, [
        [null],
      ]).status,
      CheckStatus.fail,
    );
    expect(validateMetric(scenario, []).status, CheckStatus.error);
    expect(
      validateMetric(scenario, [
        [1, 2],
      ]).status,
      CheckStatus.error,
    );
    expect(
      validateMetric(scenario, [
        [1],
        [2],
      ]).status,
      CheckStatus.error,
    );
    expect(
      validateMetric(scenario, [
        ['not a number'],
      ]).status,
      CheckStatus.error,
    );
  });

  test('supports decimal precision beyond JavaScript safe integer range', () {
    final json = jsonDecode(source) as Map<String, dynamic>;
    json['expected'] = {
      'value': '99999999999999999999.123456',
      'tolerance': '0.000001',
    };
    final precise = MetricScenario.fromJson(jsonEncode(json));
    expect(
      validateMetric(precise, [
        ['99999999999999999999.123457'],
      ]).status,
      CheckStatus.pass,
    );
    expect(
      validateMetric(precise, [
        ['99999999999999999999.123458'],
      ]).status,
      CheckStatus.fail,
    );
  });

  test('supports explicitly expected NULL', () {
    final json = jsonDecode(source) as Map<String, dynamic>;
    json['expected'] = {'value': null, 'tolerance': '0'};
    final nullable = MetricScenario.fromJson(jsonEncode(json));
    expect(
      validateMetric(nullable, [
        [null],
      ]).status,
      CheckStatus.pass,
    );
    expect(
      validateMetric(nullable, [
        [0],
      ]).status,
      CheckStatus.fail,
    );
  });

  test(
    'rejects unknown schema, negative tolerance and invalid fixture types',
    () {
      final json = jsonDecode(source) as Map<String, dynamic>;
      json['schema_version'] = 2;
      expect(
        () => MetricScenario.fromJson(jsonEncode(json)),
        throwsFormatException,
      );
      json['schema_version'] = 1;
      json['expected']['tolerance'] = '-0.01';
      expect(
        () => MetricScenario.fromJson(jsonEncode(json)),
        throwsFormatException,
      );
      json['expected']['tolerance'] = '0.01';
      json['tables'][0]['columns'][0]['type'] = 'INTEGER); DROP TABLE orders';
      expect(
        () => MetricScenario.fromJson(jsonEncode(json)),
        throwsFormatException,
      );
    },
  );
}
