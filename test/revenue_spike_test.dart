import 'package:kpi_crash_test_core/revenue_spike.dart';
import 'package:test/test.dart';

void main() {
  test('detects an inflated revenue result', () {
    final result = validateRevenue([
      ['250.00'],
    ]);
    expect(result.status, CheckStatus.fail);
    expect(result.deltaCents, 10000);
  });

  test('accepts expected revenue and tolerance boundary', () {
    expect(
      validateRevenue([
        ['150.00'],
      ]).status,
      CheckStatus.pass,
    );
    expect(
      validateRevenue([
        ['149.99'],
      ]).status,
      CheckStatus.pass,
    );
    expect(
      validateRevenue([
        ['150.01'],
      ]).status,
      CheckStatus.pass,
    );
    expect(
      validateRevenue([
        ['150.02'],
      ]).status,
      CheckStatus.fail,
    );
  });

  test('distinguishes NULL and invalid scalar shapes', () {
    expect(
      validateRevenue([
        [null],
      ]).status,
      CheckStatus.fail,
    );
    expect(validateRevenue([]).status, CheckStatus.error);
    expect(
      validateRevenue([
        [1, 2],
      ]).status,
      CheckStatus.error,
    );
    expect(
      validateRevenue([
        [1],
        [2],
      ]).status,
      CheckStatus.error,
    );
    expect(
      validateRevenue([
        ['not a number'],
      ]).status,
      CheckStatus.error,
    );
  });
}
