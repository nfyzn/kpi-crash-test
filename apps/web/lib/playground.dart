import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kpi_crash_test_core/revenue_spike.dart';
import 'package:web/web.dart' as web;

import 'browser_query.dart';
import 'playground_sql.dart';

const _accent = Color(0xFF087F72);
const _ink = Color(0xFF1E293B);
const _muted = Color(0xFF64748B);

class ScenarioChoice {
  const ScenarioChoice(this.title, this.asset);
  final String title;
  final String asset;
}

const _choices = [
  ScenarioChoice('Duplicate payments', revenueScenarioAsset),
  ScenarioChoice(
    'Missing payment',
    'packages/kpi_crash_test_core/scenarios/revenue_missing_payment.json',
  ),
];

class PlaygroundPage extends StatefulWidget {
  const PlaygroundPage({super.key});

  @override
  State<PlaygroundPage> createState() => _PlaygroundPageState();
}

class _PlaygroundPageState extends State<PlaygroundPage> {
  final _editor = TextEditingController(text: failingQuery.trim());
  MetricScenario? _scenario;
  BrowserQuery? _query;
  MetricReport? _report;
  String? _reportJson;
  String? _loadError;
  Duration? _duration;
  int _selection = 0;
  bool _loading = true;

  bool get _running => _query != null;

  @override
  void initState() {
    super.initState();
    _loadScenario(0);
  }

  @override
  void dispose() {
    _query?.cancel();
    _editor.dispose();
    super.dispose();
  }

  void _clearReport() {
    _report = null;
    _reportJson = null;
    _duration = null;
    web.document.documentElement?.removeAttribute('data-playground-report');
  }

  Future<void> _loadScenario(int index) async {
    setState(() {
      _selection = index;
      _loading = true;
      _loadError = null;
      _scenario = null;
      _clearReport();
    });
    try {
      final scenario = MetricScenario.fromJson(
        await rootBundle.loadString(_choices[index].asset),
      );
      if (!mounted || _selection != index) return;
      setState(() {
        _scenario = scenario;
        _loading = false;
      });
      web.document.documentElement?.setAttribute(
        'data-playground-scenario',
        scenario.id,
      );
    } catch (error) {
      if (!mounted || _selection != index) return;
      setState(() {
        _loadError = 'Could not load scenario: $error';
        _loading = false;
      });
    }
  }

  void _setQuery(String sql) {
    setState(() {
      _editor.text = sql.trim();
      _clearReport();
    });
  }

  Future<void> _run() async {
    final scenario = _scenario;
    if (scenario == null || _running) return;
    final sql = _editor.text;
    final invalid = validatePlaygroundSql(sql);
    if (invalid != null) {
      _publish(
        MetricReport(
          scenario: scenario,
          status: CheckStatus.unsupported,
          message: invalid,
        ),
        sql,
        null,
      );
      return;
    }
    final query = BrowserQuery(scenario);
    setState(() {
      _query = query;
      _clearReport();
    });
    final elapsed = Stopwatch()..start();
    MetricReport report;
    try {
      report = validateMetric(scenario, await query.run(sql));
    } on QueryCancelled {
      report = MetricReport(
        scenario: scenario,
        status: CheckStatus.error,
        message: 'Query cancelled.',
      );
    } on TimeoutException {
      report = MetricReport(
        scenario: scenario,
        status: CheckStatus.error,
        message: 'Query exceeded the execution time limit.',
      );
    } catch (error) {
      report = MetricReport(
        scenario: scenario,
        status: CheckStatus.error,
        message: error.toString(),
      );
    }
    elapsed.stop();
    if (!mounted || _query != query) return;
    _publish(report, sql, query.engineVersion, elapsed.elapsed);
  }

  void _publish(
    MetricReport report,
    String sql,
    String? engine, [
    Duration? elapsed,
  ]) {
    final json = const JsonEncoder.withIndent(
      '  ',
    ).convert(report.toJson(query: sql, engineVersion: engine));
    setState(() {
      _query = null;
      _report = report;
      _reportJson = json;
      _duration = elapsed;
    });
    web.document.documentElement?.setAttribute('data-playground-report', json);
  }

  Future<void> _copy() async {
    final json = _reportJson;
    if (json == null) return;
    await Clipboard.setData(ClipboardData(text: json));
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Report copied')));
  }

  void _download() {
    final json = _reportJson;
    final report = _report;
    if (json == null || report == null) return;
    final blob = web.Blob(
      [json.toJS].toJS,
      web.BlobPropertyBag(type: 'application/json'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = '${report.scenario.id}-report.json';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F6F8),
    body: SafeArea(
      child: Column(
        children: [
          _header(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scenario = _scenario;
                if (_loading)
                  return const Center(child: CircularProgressIndicator());
                if (scenario == null)
                  return Center(
                    child: Text(_loadError ?? 'Scenario unavailable'),
                  );
                final side = _scenarioPanel(scenario);
                final workspace = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _editorPanel(),
                    const SizedBox(height: 16),
                    _resultPanel(scenario),
                  ],
                );
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1400),
                      child: constraints.maxWidth >= 1000
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(width: 350, child: side),
                                const SizedBox(width: 20),
                                Expanded(child: workspace),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                side,
                                const SizedBox(height: 20),
                                workspace,
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _header() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'KPI Crash Test',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: _ink,
                ),
              ),
              Text(
                'SQL Playground',
                style: TextStyle(fontSize: 13, color: _muted),
              ),
            ],
          ),
        ),
        const Icon(Icons.lock_outline, color: _accent, size: 16),
        const SizedBox(width: 6),
        const Text(
          'Local preview',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _panel({required Widget child}) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: child,
  );

  Widget _title(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: _ink,
    ),
  );

  Widget _scenarioPanel(MetricScenario scenario) {
    final source = jsonDecode(scenario.source) as Map<String, dynamic>;
    final tables = source['tables'] as List;
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('Test scenario'),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            initialValue: _selection,
            decoration: const InputDecoration(
              labelText: 'Scenario',
              border: OutlineInputBorder(),
            ),
            isExpanded: true,
            items: [
              for (var index = 0; index < _choices.length; index++)
                DropdownMenuItem(
                  value: index,
                  child: Text(_choices[index].title),
                ),
            ],
            onChanged: _running
                ? null
                : (index) {
                    if (index != null && index != _selection)
                      _loadScenario(index);
                  },
          ),
          const SizedBox(height: 20),
          Text(
            scenario.metric.id,
            style: const TextStyle(color: _accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            scenario.metric.definition,
            style: const TextStyle(color: _ink, height: 1.45),
          ),
          const SizedBox(height: 8),
          Text(
            'Grain: ${scenario.metric.grain}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          _title('Fixture data'),
          for (final table in tables) ...[
            const SizedBox(height: 16),
            Text(
              table['name'].toString(),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 4),
            _fixtureTable(table as Map<String, dynamic>),
          ],
        ],
      ),
    );
  }

  Widget _fixtureTable(Map<String, dynamic> table) {
    final columns = table['columns'] as List;
    final rows = table['rows'] as List;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 40,
        dataRowMinHeight: 34,
        dataRowMaxHeight: 34,
        horizontalMargin: 8,
        columnSpacing: 16,
        headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
        columns: [
          for (final column in columns)
            DataColumn(
              label: Tooltip(
                message: column['type'].toString(),
                child: Text(
                  column['name'].toString(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
        rows: [
          for (final row in rows)
            DataRow(
              cells: [
                for (final value in row as List)
                  DataCell(
                    Text(
                      value?.toString() ?? 'NULL',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _editorPanel() => _panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _title('SQL query')),
            TextButton(
              onPressed: _running ? null : () => _setQuery(failingQuery),
              child: const Text('Buggy example'),
            ),
            TextButton(
              onPressed: _running ? null : () => _setQuery(referenceQuery),
              child: const Text('Reference query'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _editor,
          enabled: !_running,
          minLines: 8,
          maxLines: 14,
          maxLength: 20000,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            height: 1.55,
            color: _ink,
          ),
          decoration: const InputDecoration(
            hintText: 'SELECT …',
            labelText: 'SQL editor',
            filled: true,
            fillColor: Color(0xFFF8FAFC),
            border: OutlineInputBorder(),
          ),
          onChanged: (_) {
            if (_report != null) setState(_clearReport);
          },
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _running ? null : _run,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Run test'),
            ),
            if (_running)
              OutlinedButton.icon(
                onPressed: () => _query?.cancel(),
                icon: const Icon(Icons.stop),
                label: const Text('Cancel'),
              ),
            if (_running)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            if (!_running)
              const Text(
                'DuckDB SQL · single read query',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _resultPanel(MetricScenario scenario) {
    final report = _report;
    final color = switch (report?.status) {
      CheckStatus.pass => const Color(0xFF16834F),
      CheckStatus.fail => const Color(0xFFB91C1C),
      CheckStatus.error || CheckStatus.unsupported => const Color(0xFFB45309),
      null => _muted,
    };
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _title('Test result')),
              if (_reportJson != null)
                TextButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.copy_outlined, size: 16),
                  label: const Text('Copy JSON'),
                ),
              if (_reportJson != null)
                IconButton(
                  onPressed: _download,
                  tooltip: 'Download JSON',
                  icon: const Icon(Icons.download_outlined),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  report?.status == CheckStatus.pass
                      ? Icons.check_circle_outline
                      : report == null
                      ? Icons.info_outline
                      : Icons.error_outline,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _running
                        ? 'Running…'
                        : report?.status.name.toUpperCase() ?? 'Ready to test',
                    style: TextStyle(fontWeight: FontWeight.w800, color: color),
                  ),
                ),
                if (_duration != null)
                  Text(
                    '${_duration!.inMilliseconds} ms',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _value('Expected', scenario.expected?.toString() ?? 'NULL'),
              _value(
                'Actual',
                report == null
                    ? '—'
                    : report.status == CheckStatus.error ||
                          report.status == CheckStatus.unsupported
                    ? '—'
                    : report.actual?.toString() ?? 'NULL',
              ),
              _value(
                'Difference',
                report?.delta == null ? '—' : _signedDelta(report!.delta!),
                color: color,
              ),
              _value('Tolerance', scenario.tolerance.toString()),
            ],
          ),
          if (report?.delta != null &&
              scenario.expected != null &&
              scenario.expected!.units != BigInt.zero) ...[
            const SizedBox(height: 8),
            Text(
              'Relative difference: ${_relativeDelta(report!.delta!, scenario.expected!)}',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ],
          if (report?.message != null) ...[
            const SizedBox(height: 14),
            SelectableText(
              report!.message!,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ] else if (report?.status == CheckStatus.fail) ...[
            const SizedBox(height: 14),
            const Text(
              'The query result differs from the declared business rule. Inspect the fixture rows and query to reproduce the mismatch.',
              style: TextStyle(color: _muted, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  String _signedDelta(DecimalValue delta) =>
      delta.units > BigInt.zero ? '+$delta' : delta.toString();

  String _relativeDelta(DecimalValue delta, DecimalValue expected) {
    final numerator =
        delta.units.abs() *
        BigInt.from(10).pow(expected.scale) *
        BigInt.from(10000);
    final denominator = expected.units.abs() * BigInt.from(10).pow(delta.scale);
    final rounded =
        (numerator * BigInt.two + denominator) ~/ (denominator * BigInt.two);
    final digits = rounded.toString().padLeft(3, '0');
    final split = digits.length - 2;
    final sign = delta.units.isNegative
        ? '-'
        : delta.units > BigInt.zero
        ? '+'
        : '';
    return '$sign${digits.substring(0, split)}.${digits.substring(split)}%';
  }

  Widget _value(String label, String value, {Color color = _ink}) => Container(
    constraints: const BoxConstraints(minWidth: 132, maxWidth: 250),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
        const SizedBox(height: 6),
        SelectableText(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            fontFamily: 'monospace',
            color: color,
          ),
        ),
      ],
    ),
  );
}
