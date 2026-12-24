import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/bottom_sheets.dart';
import '../../../core/widgets/spinner.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import 'wait_chart.dart';

/// The saved Step 06 results, exactly as scored. Nothing is calculated here
/// and there are no placeholder numbers.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late final Future<Map<String, dynamic>> _results = _load();
  int _selected = 0;
  bool _showEma = true;

  Future<Map<String, dynamic>> _load() async =>
      jsonDecode(await rootBundle.loadString('assets/evaluation_results.json'))
          as Map<String, dynamic>;

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Analytics',
    children: [
      FutureBuilder(
        future: _results,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: Spinner());
          }
          final results = snapshot.data;
          final scenarios = (results?['scenarios'] as List? ?? const [])
              .cast<Map<String, dynamic>>();
          if (scenarios.isEmpty) {
            return const TeleQueueCard(
              child: Text(
                'No experimental results yet — run the synthetic replay.',
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PickerField(
                label: 'Test scenario',
                value: scenarios[_selected]['name'] as String,
                onTap: () async {
                  final i = await pickOption(
                    context,
                    title: 'Test scenario',
                    options: [
                      for (final scenario in scenarios)
                        scenario['name'] as String,
                    ],
                    selected: _selected,
                  );
                  if (i != null && mounted) setState(() => _selected = i);
                },
              ),
              const SizedBox(height: 12),
              ..._scenario(scenarios[_selected], results!),
              Text(
                'Synthetic test data, not real patients.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          );
        },
      ),
    ],
  );

  List<Widget> _scenario(
    Map<String, dynamic> scenario,
    Map<String, dynamic> results,
  ) {
    final text = Theme.of(context).textTheme;
    String value(String key) {
      final number = (scenario[key] as num).toStringAsFixed(2);
      return '${number == '-0.00' ? '0.00' : number} min';
    }

    final method = _showEma ? 'ema' : 'fixed';
    final notScored = scenario['notScored'] as int;
    final points = [
      for (final point
          in (scenario['sample'] as List).cast<Map<String, dynamic>>())
        WaitPoint(
          entry: point['entry'] as String,
          actual: (point['actual'] as num).toDouble(),
          fixed: (point['fixed'] as num).toDouble(),
          ema: (point['ema'] as num).toDouble(),
        ),
    ];
    return [
      SegmentedPills(
        options: const {false: 'Fixed-Average', true: 'EMA'},
        selected: _showEma,
        onSelected: (value) => setState(() => _showEma = value),
      ),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _metric('MAE', value('${method}MAE'))),
            const SizedBox(width: 12),
            Expanded(child: _metric('MBE', value('${method}MBE'))),
          ],
        ),
      ),
      WaitChart(
        key: ValueKey(scenario['id']),
        showEma: _showEma,
        points: points,
      ),
      DetailsTile(
        key: ValueKey('details ${scenario['id']}'),
        title: 'Details',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MAE: Fixed ${value('fixedMAE')}, EMA ${value('emaMAE')}\n'
              'MBE: Fixed ${value('fixedMBE')}, EMA ${value('emaMBE')}\n'
              'EMA MAE − Fixed MAE: ${value('deltaMAE')}',
            ),
            const SizedBox(height: 8),
            Text(
              'MAE is the average error; lower is better. A negative MBE means '
              'waits were underpredicted.\n'
              'Chart: session 1 of 10, held-out data. EMA alpha ${results['alpha']}, '
              'fixed average ${results['initialMeanMin']} min. '
              '${scenario['checkpoints']} checkpoints, '
              '${scenario['patients']} patients.'
              '${notScored > 0 ? ' $notScored forecasts were not scored because the patient cancelled.' : ''}'
              '${scenario['id'] == 'S06' ? '\nPriority approvals change the order here, so this is kept separate from the normal FIFO scenarios.' : ''}',
              style: text.bodySmall,
            ),
            const SizedBox(height: 12),
            WaitTable(points: points),
          ],
        ),
      ),
    ];
  }

  Widget _metric(String name, String value) => TeleQueueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
      ],
    ),
  );
}
