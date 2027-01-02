import 'dart:async';
import 'dart:js_interop';

import 'package:kpi_crash_test_core/revenue_spike.dart';

@JS('kpiCreateDuckDB')
external _DuckDbSession _createDuckDb();

extension type _DuckDbSession(JSObject _) implements JSObject {
  external JSPromise<JSAny?> execute(String sql);
  external JSPromise<JSArray<JSArray<JSAny?>>> queryRows(String sql);
  external void terminate();
}

class QueryCancelled implements Exception {
  const QueryCancelled();
  @override
  String toString() => 'Query cancelled';
}

/// A disposable browser query. Each instance owns one DuckDB worker.
class BrowserQuery {
  BrowserQuery(this.scenario);
  final MetricScenario scenario;
  final _cancelled = Completer<void>();
  _DuckDbSession? _session;
  bool _used = false;
  String? engineVersion;

  Future<T> _race<T>(Future<T> task, Duration timeout) => Future.any([
    task.timeout(timeout),
    _cancelled.future.then<T>((_) => throw const QueryCancelled()),
  ]);

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
    _session?.terminate();
  }

  Future<List<List<Object?>>> run(
    String sql, {
    Duration timeout = const Duration(seconds: 2),
    void Function()? onQueryStarted,
  }) async {
    if (_used) throw StateError('BrowserQuery can only run once');
    _used = true;
    if (_cancelled.isCompleted) throw const QueryCancelled();
    final session = _createDuckDb();
    _session = session;
    try {
      await _race(_prepare(session), const Duration(seconds: 15));
      final pending = session.queryRows(sql).toDart;
      onQueryStarted?.call();
      final rows = await _race(pending, timeout);
      return rows.toDart
          .map((row) => row.toDart.map((value) => value?.dartify()).toList())
          .toList();
    } finally {
      session.terminate();
      _session = null;
    }
  }

  Future<void> _prepare(_DuckDbSession session) async {
    const settings = [
      'SET enable_external_access = false',
      'SET autoinstall_known_extensions = false',
      'SET autoload_known_extensions = false',
      "SET memory_limit = '128MB'",
      'SET threads = 1',
    ];
    for (final statement in [...settings, ...scenario.fixtureStatements]) {
      if (_cancelled.isCompleted) throw const QueryCancelled();
      await session.execute(statement).toDart;
    }
    await session.execute('SET lock_configuration = true').toDart;
    final version = await session.queryRows('SELECT version()').toDart;
    engineVersion = version.toDart.single.toDart.single?.dartify().toString();
  }
}

Future<MetricReport> runBrowserRevenueQuery(
  MetricScenario scenario,
  String sql,
) async {
  try {
    return validateMetric(scenario, await BrowserQuery(scenario).run(sql));
  } catch (error) {
    return MetricReport(
      scenario: scenario,
      status: CheckStatus.error,
      message: error.toString(),
    );
  }
}
