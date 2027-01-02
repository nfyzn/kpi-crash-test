import 'package:test/test.dart';
import '../apps/web/lib/playground_sql.dart';

void main() {
  test('accepts SELECT, CTE, comments and quoted semicolons', () {
    expect(validatePlaygroundSql('SELECT 1;'), isNull);
    expect(
      validatePlaygroundSql('WITH x AS (SELECT 1) SELECT * FROM x'),
      isNull,
    );
    expect(validatePlaygroundSql("SELECT 'a;b', 'DROP' -- comment"), isNull);
  });
  test('rejects empty, mutation and multi-statement queries', () {
    expect(validatePlaygroundSql(' '), isNotNull);
    expect(validatePlaygroundSql('DROP TABLE orders'), isNotNull);
    expect(validatePlaygroundSql('SELECT 1; SELECT 2'), isNotNull);
    expect(
      validatePlaygroundSql('WITH x AS (SELECT 1) DELETE FROM orders'),
      isNotNull,
    );
    expect(validatePlaygroundSql("SELECT 'unterminated"), isNotNull);
  });
}
