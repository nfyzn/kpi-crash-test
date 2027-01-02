/// The local prototype accepts a single read query. This is a conservative
/// input constraint; worker isolation and DuckDB settings are independent.
String? validatePlaygroundSql(String sql) {
  if (sql.trim().isEmpty) return 'Enter a SQL query.';
  if (sql.length > 20000) return 'Query exceeds 20,000 characters.';
  final tokenizer = RegExp(
    r'''--[^\r\n]*|/\*[\s\S]*?\*/|'(?:''|[^'])*'|"(?:""|[^"])*"|[A-Za-z_][A-Za-z0-9_]*|[^\s]''',
  );
  final tokens = tokenizer
      .allMatches(sql)
      .map((match) => match.group(0)!)
      .where((token) => !token.startsWith('--') && !token.startsWith('/*'))
      .toList();
  if (tokens.isEmpty) return 'Enter a SQL query.';
  if (!['SELECT', 'WITH'].contains(tokens.first.toUpperCase())) {
    return 'Only SELECT and WITH queries are supported in this preview.';
  }
  const blocked = {
    'INSERT',
    'UPDATE',
    'DELETE',
    'CREATE',
    'DROP',
    'COPY',
    'ATTACH',
    'DETACH',
    'INSTALL',
    'LOAD',
    'SET',
    'CALL',
    'PRAGMA',
    'EXPORT',
    'IMPORT',
    'ALTER',
    'TRUNCATE',
    'VACUUM',
    'MERGE',
    'CHECKPOINT',
  };
  for (var index = 0; index < tokens.length; index++) {
    final token = tokens[index];
    if (token == ';' && index != tokens.length - 1) {
      return 'Run one SQL statement at a time.';
    }
    if (blocked.contains(token.toUpperCase())) {
      return 'Unsupported statement or keyword: $token.';
    }
    if (token == "'" || token == '"' || token == r'$') {
      return 'Unsupported or incomplete SQL quote.';
    }
  }
  return null;
}
