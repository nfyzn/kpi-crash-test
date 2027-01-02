import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kpi_crash_test_core/revenue_spike.dart';
import 'package:web/web.dart' as web;

import 'browser_query.dart';
import 'playground_sql.dart';
import 'sql_editor.dart';

const _accent = Color(0xFF087F72);
const _ink = Color(0xFF1E293B);
const _muted = Color(0xFF69717D);
const _border = Color(0xFFDCE0E5);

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
  final _editor = SqlEditorController(text: failingQuery.trim());
  MetricScenario? _scenario;
  BrowserQuery? _query;
  MetricReport? _report;
  String? _reportJson;
  String? _loadError;
  Duration? _duration;
  int _selection = 0;
  bool _loading = true;
  double _leftFraction = 0.34;
  double _editorFraction = 0.55;
  int _scenarioTab = 0;
  int _resultTab = 0;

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
      _resultTab = 0;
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
      _resultTab = 0;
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
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter, control: true):
          _runIfReady,
      const SingleActivator(LogicalKeyboardKey.enter, meta: true): _runIfReady,
    },
    child: Scaffold(
      backgroundColor: const Color(0xFFF0F1F3),
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (_loading)
                    return const Center(child: CircularProgressIndicator());
                  final scenario = _scenario;
                  if (scenario == null)
                    return Center(
                      child: Text(_loadError ?? 'Scenario unavailable'),
                    );
                  final wide =
                      constraints.maxWidth >= 900 &&
                      constraints.maxHeight >= 520;
                  if (!wide) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 360,
                            child: _scenarioPanel(scenario),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(height: 440, child: _editorPanel()),
                          const SizedBox(height: 8),
                          SizedBox(height: 340, child: _resultPanel(scenario)),
                        ],
                      ),
                    );
                  }
                  final availableWidth = constraints.maxWidth - 24;
                  final sidebar = (availableWidth * _leftFraction)
                      .clamp(320.0, availableWidth - 460)
                      .toDouble();
                  return Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: sidebar,
                          child: _scenarioPanel(scenario),
                        ),
                        _splitter(
                          axis: Axis.horizontal,
                          onUpdate: (delta) => setState(() {
                            _leftFraction = ((sidebar + delta) / availableWidth)
                                .clamp(0.25, 0.62);
                          }),
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, right) {
                              final availableHeight = right.maxHeight - 8;
                              final editorHeight =
                                  (availableHeight * _editorFraction)
                                      .clamp(230.0, availableHeight - 200)
                                      .toDouble();
                              return Column(
                                children: [
                                  SizedBox(
                                    height: editorHeight,
                                    child: _editorPanel(),
                                  ),
                                  _splitter(
                                    axis: Axis.vertical,
                                    onUpdate: (delta) => setState(() {
                                      _editorFraction =
                                          ((editorHeight + delta) /
                                                  availableHeight)
                                              .clamp(0.3, 0.75);
                                    }),
                                  ),
                                  Expanded(child: _resultPanel(scenario)),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _runIfReady() {
    if (!_running && _scenario != null) _run();
  }

  Widget _splitter({
    required Axis axis,
    required ValueChanged<double> onUpdate,
  }) => Semantics(
    container: true,
    label: axis == Axis.horizontal
        ? 'Resize scenario panel'
        : 'Resize editor panel',
    onIncrease: () => onUpdate(24),
    onDecrease: () => onUpdate(-24),
    child: MouseRegion(
      cursor: axis == Axis.horizontal
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: axis == Axis.horizontal
            ? (event) => onUpdate(event.delta.dx)
            : null,
        onVerticalDragUpdate: axis == Axis.vertical
            ? (event) => onUpdate(event.delta.dy)
            : null,
        child: SizedBox(
          width: axis == Axis.horizontal ? 8 : double.infinity,
          height: axis == Axis.vertical ? 8 : double.infinity,
          child: Center(
            child: Container(
              width: axis == Axis.horizontal ? 2 : 30,
              height: axis == Axis.vertical ? 2 : 30,
              decoration: BoxDecoration(
                color: const Color(0xFFBBC1C8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header() => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: Color(0xFF25282D),
      border: Border(bottom: BorderSide(color: Color(0xFF101317))),
    ),
    child: Row(
      children: [
        const Icon(Icons.terminal_rounded, size: 23, color: Color(0xFF8DD9C5)),
        const SizedBox(width: 8),
        const Text(
          'KPI Crash Test',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(width: 12),
        Container(height: 18, width: 1, color: const Color(0xFF555A62)),
        const SizedBox(width: 12),
        const Expanded(
          child: Text(
            'Playground',
            style: TextStyle(color: Color(0xFFCFD2D7), fontSize: 13),
          ),
        ),
        const Icon(Icons.computer_outlined, size: 16, color: Color(0xFFB2BBC5)),
        const SizedBox(width: 6),
        const Text(
          'DuckDB · Local',
          style: TextStyle(color: Color(0xFFB2BBC5), fontSize: 12),
        ),
      ],
    ),
  );

  Widget _panel({required Widget child}) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  Widget _bar({required Widget child, double height = 41}) => Container(
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: const BoxDecoration(
      color: Color(0xFFF7F8F9),
      border: Border(bottom: BorderSide(color: _border)),
    ),
    child: child,
  );

  Widget _tab(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    selected: selected,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? _accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _ink : _muted,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    ),
  );

  Widget _heading(String label) => Text(
    label,
    style: const TextStyle(
      fontWeight: FontWeight.w700,
      fontSize: 14,
      color: _ink,
    ),
  );

  Widget _scenarioPanel(MetricScenario scenario) {
    final source = jsonDecode(scenario.source) as Map<String, dynamic>;
    final tables = source['tables'] as List;
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _bar(
            child: Row(
              children: [
                const Icon(Icons.list_alt, size: 17, color: _muted),
                const SizedBox(width: 7),
                const Text(
                  'Test case',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_selection + 1} / ${_choices.length}',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: DropdownButtonFormField<int>(
              initialValue: _selection,
              decoration: const InputDecoration(
                labelText: 'Scenario',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
              isExpanded: true,
              items: [
                for (var index = 0; index < _choices.length; index++)
                  DropdownMenuItem(
                    value: index,
                    child: Text(
                      _choices[index].title,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
              onChanged: _running
                  ? null
                  : (index) {
                      if (index != null && index != _selection)
                        _loadScenario(index);
                    },
            ),
          ),
          Row(
            children: [
              _tab(
                'Description',
                selected: _scenarioTab == 0,
                onTap: () => setState(() => _scenarioTab = 0),
              ),
              _tab(
                'Schema',
                selected: _scenarioTab == 1,
                onTap: () => setState(() => _scenarioTab = 1),
              ),
            ],
          ),
          const Divider(height: 1, color: _border),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _scenarioTab == 0
                  ? _description(scenario, tables)
                  : _schema(tables),
            ),
          ),
        ],
      ),
    );
  }

  Widget _description(MetricScenario scenario, List tables) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _choices[_selection].title,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: _ink,
          fontSize: 20,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        scenario.metric.id,
        style: const TextStyle(
          fontFamily: sqlFont,
          color: _accent,
          fontSize: 12,
        ),
      ),
      const SizedBox(height: 16),
      _heading('Business rule'),
      const SizedBox(height: 6),
      Text(
        scenario.metric.definition,
        style: const TextStyle(color: _ink, fontSize: 13, height: 1.6),
      ),
      const SizedBox(height: 8),
      Text(
        'Grain: ${scenario.metric.grain}',
        style: const TextStyle(color: _muted, fontSize: 12),
      ),
      const SizedBox(height: 8),
      const Text(
        'Output: one row, one numeric column',
        style: TextStyle(color: _muted, fontSize: 12),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: const BoxDecoration(
          color: Color(0xFFF4F6F6),
          border: Border(left: BorderSide(color: _accent, width: 3)),
        ),
        child: Row(
          children: [
            Expanded(
              child: _smallValue(
                'Expected',
                scenario.expected?.toString() ?? 'NULL',
              ),
            ),
            Expanded(
              child: _smallValue('Tolerance', scenario.tolerance.toString()),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      _heading('Fixture data'),
      const SizedBox(height: 8),
      for (final table in tables) ...[
        _tableHeading(table as Map<String, dynamic>),
        const SizedBox(height: 4),
        _fixtureTable(table, schemaOnly: false),
        const SizedBox(height: 14),
      ],
    ],
  );

  Widget _schema(List tables) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _heading('Table schema'),
      const SizedBox(height: 12),
      for (final table in tables) ...[
        _tableHeading(table as Map<String, dynamic>),
        const SizedBox(height: 6),
        _fixtureTable(table, schemaOnly: true),
        const SizedBox(height: 18),
      ],
    ],
  );

  Widget _tableHeading(Map<String, dynamic> table) => Row(
    children: [
      const Icon(Icons.table_chart_outlined, size: 15, color: _muted),
      const SizedBox(width: 5),
      Text(
        table['name'].toString(),
        style: const TextStyle(
          fontFamily: sqlFont,
          fontSize: 12,
          color: _ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      const Spacer(),
      Text(
        '${(table['rows'] as List).length} rows',
        style: const TextStyle(fontSize: 11, color: _muted),
      ),
    ],
  );

  Widget _fixtureTable(Map<String, dynamic> table, {required bool schemaOnly}) {
    final columns = table['columns'] as List;
    final rows = table['rows'] as List;
    final headers = schemaOnly
        ? ['Column', 'Data type']
        : columns.map((col) => col['name'].toString()).toList();
    final values = schemaOnly
        ? [
            for (final col in columns) [col['name'], col['type']],
          ]
        : rows;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              headingRowHeight: 32,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 30,
              horizontalMargin: 12,
              columnSpacing: 18,
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF6F7F8)),
              columns: [
                for (final header in headers)
                  DataColumn(
                    label: Text(
                      header,
                      style: const TextStyle(
                        fontFamily: sqlFont,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
              rows: [
                for (final row in values)
                  DataRow(
                    cells: [
                      for (final value in row as List)
                        DataCell(
                          Text(
                            value?.toString() ?? 'NULL',
                            style: const TextStyle(
                              fontFamily: sqlFont,
                              fontSize: 11,
                              color: _ink,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _editorPanel() => _panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bar(
          child: Row(
            children: [
              const Icon(Icons.code, size: 17, color: _accent),
              const SizedBox(width: 6),
              const Text(
                'query.sql',
                style: TextStyle(
                  fontFamily: sqlFont,
                  color: _ink,
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _running ? null : () => _setQuery(failingQuery),
                child: const Text(
                  'Buggy example',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: _running ? null : () => _setQuery(referenceQuery),
                child: const Text(
                  'Reference query',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SqlEditor(
            controller: _editor,
            readOnly: _running,
            onChanged: (_) {
              if (_report != null) setState(_clearReport);
            },
          ),
        ),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF7F8F9),
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: _running ? null : _run,
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFE0E4E8),
                  disabledForegroundColor: _muted,
                  animationDuration: Duration.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  minimumSize: const Size(88, 34),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 19),
                label: const Text(
                  'Run test',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ),
              if (_running) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _query?.cancel(),
                  icon: const Icon(Icons.stop, size: 16),
                  label: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ] else ...[
                const SizedBox(width: 10),
                const Text(
                  'Ctrl + Enter',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ],
              const Spacer(),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _editor,
                builder: (context, value, _) {
                  final position = value.selection.baseOffset.clamp(
                    0,
                    value.text.length,
                  );
                  final before = value.text.substring(0, position);
                  final line = before.split('\n').length;
                  final col = before.length - before.lastIndexOf('\n');
                  return Text(
                    'Ln $line, Col $col',
                    style: const TextStyle(
                      color: _muted,
                      fontFamily: sqlFont,
                      fontSize: 11,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _resultPanel(MetricScenario scenario) {
    final report = _report;
    final color = switch (report?.status) {
      CheckStatus.pass => const Color(0xFF138047),
      CheckStatus.fail => const Color(0xFFBE3832),
      CheckStatus.error || CheckStatus.unsupported => const Color(0xFFA56213),
      null => _muted,
    };
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _bar(
            child: Row(
              children: [
                _tab(
                  'Result',
                  selected: _resultTab == 0,
                  onTap: () => setState(() => _resultTab = 0),
                ),
                _tab(
                  'JSON',
                  selected: _resultTab == 1,
                  onTap: () => setState(() => _resultTab = 1),
                ),
                const Spacer(),
                if (_reportJson != null) ...[
                  IconButton(
                    onPressed: _copy,
                    tooltip: 'Copy JSON',
                    icon: const Icon(Icons.copy_outlined, size: 17),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: _download,
                    tooltip: 'Download JSON',
                    icon: const Icon(Icons.download_outlined, size: 19),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _resultTab == 1
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: SelectableText(
                      _reportJson ?? 'Run a test to view its JSON report.',
                      style: const TextStyle(
                        fontFamily: sqlFont,
                        fontSize: 12,
                        color: _ink,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              report?.status == CheckStatus.pass
                                  ? Icons.check_circle_outline
                                  : report == null
                                  ? Icons.info_outline
                                  : Icons.error_outline,
                              color: color,
                              size: 19,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _running
                                    ? 'Running…'
                                    : report?.status.name.toUpperCase() ??
                                          'Ready to test',
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (_duration != null)
                              Text(
                                '${_duration!.inMilliseconds} ms',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Divider(height: 1, color: _border),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 24,
                          runSpacing: 16,
                          children: [
                            _value(
                              'Expected',
                              scenario.expected?.toString() ?? 'NULL',
                            ),
                            _value(
                              'Actual',
                              report == null ||
                                      report.status == CheckStatus.error ||
                                      report.status == CheckStatus.unsupported
                                  ? '—'
                                  : report.actual?.toString() ?? 'NULL',
                            ),
                            _value(
                              'Difference',
                              report?.delta == null
                                  ? '—'
                                  : _signedDelta(report!.delta!),
                              color: color,
                            ),
                            _value('Tolerance', scenario.tolerance.toString()),
                          ],
                        ),
                        if (report?.delta != null &&
                            scenario.expected != null &&
                            scenario.expected!.units != BigInt.zero) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Relative difference: ${_relativeDelta(report!.delta!, scenario.expected!)}',
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                        if (report?.message != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            color: const Color(0xFFFCF6ED),
                            child: SelectableText(
                              report!.message!,
                              style: TextStyle(
                                color: color,
                                fontFamily: sqlFont,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ] else if (report?.status == CheckStatus.fail) ...[
                          const SizedBox(height: 12),
                          Text(
                            'The result exceeds the allowed tolerance. Review the query against the fixture data.',
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                        ] else if (report == null) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Run the SQL query against the selected test case.',
                            style: TextStyle(color: _muted, fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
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

  Widget _smallValue(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(
          fontFamily: sqlFont,
          fontSize: 15,
          color: _ink,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );

  Widget _value(String label, String value, {Color color = _ink}) => SizedBox(
    width: 124,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
        const SizedBox(height: 5),
        SelectableText(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            fontFamily: sqlFont,
            color: color,
          ),
        ),
      ],
    ),
  );
}
