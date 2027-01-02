import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kpi_crash_test_core/revenue_spike.dart';
import 'package:web/web.dart' as web;

import 'worker_spike.dart';

void main() => runApp(const SpikeApp());

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(title: 'KPI Crash Test', home: RevenueSpikePage());
}

class RevenueSpikePage extends StatefulWidget {
  const RevenueSpikePage({super.key});

  @override
  State<RevenueSpikePage> createState() => _RevenueSpikePageState();
}

class _RevenueSpikePageState extends State<RevenueSpikePage> {
  String _output = 'Running revenue checks…';

  @override
  void initState() {
    super.initState();
    _runChecks();
  }

  Future<void> _runChecks() async {
    final scenario = MetricScenario.fromJson(
      await rootBundle.loadString(revenueScenarioAsset),
    );
    final outcome = await runWorkerSpike(web.window.location.origin, scenario);
    web.document.documentElement?.setAttribute(
      'data-spike-status',
      outcome.success ? 'passed' : 'failed',
    );
    web.document.documentElement?.setAttribute(
      'data-spike-result',
      outcome.output,
    );
    if (mounted) setState(() => _output = outcome.output);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('KPI Crash Test · Revenue spike')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(child: SelectableText(_output)),
    ),
  );
}
