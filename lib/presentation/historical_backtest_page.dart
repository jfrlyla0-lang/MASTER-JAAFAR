import 'package:flutter/material.dart';

import '../data/historical_backtest_repository_service.dart';
import '../domain/forecast/historical_backtest_service.dart';

class HistoricalBacktestPage extends StatefulWidget {
  const HistoricalBacktestPage({super.key});

  @override
  State<HistoricalBacktestPage> createState() =>
      _HistoricalBacktestPageState();
}

class _HistoricalBacktestPageState
    extends State<HistoricalBacktestPage> {
  final HistoricalBacktestRepositoryService _repository =
      HistoricalBacktestRepositoryService();

  List<CompetitionBacktestResult> _results = [];
  bool _loading = false;
  String? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _runBacktest();
  }

  Future<void> _runBacktest() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await _repository.runAll(
        minimumCompetitionMatches: 10,
      );

      if (!mounted) return;

      setState(() {
        _results = results;
        _loaded = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _marketName(String market) {
    return switch (market) {
      'match_result' => 'نتيجة المباراة 1X2',
      'total_goals' => 'أكثر من 2.5 هدف',
      'both_teams_to_score' => 'تسجيل الفريقين',
      _ => market,
    };
  }

  Widget _metricCard(MarketBacktestMetrics metric) {
    if (metric.evaluatedMatches == 0) {
      return Card(
        child: ListTile(
          title: Text(_marketName(metric.market)),
          subtitle: const Text(
            'لا توجد مباريات كافية لتقييم هذا السوق.',
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _marketName(metric.market),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _value(
                    'الدقة',
                    '${(metric.accuracy * 100).toStringAsFixed(1)}%',
                  ),
                ),
                Expanded(
                  child: _value(
                    'Brier Score',
                    metric.brierScore.toStringAsFixed(4),
                  ),
                ),
                Expanded(
                  child: _value(
                    'Log Loss',
                    metric.logLoss.toStringAsFixed(4),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            Text(
              'المباريات المقيمة: ${metric.evaluatedMatches}',
            ),
            Text(
              'التوقعات الصحيحة: ${metric.correctPredictions}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _value(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    );
  }

  Widget _competitionCard(CompetitionBacktestResult result) {
    final report = result.report;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.competitionName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'معرّف البطولة: ${result.competitionId}',
              style: const TextStyle(
                fontSize: 11,
                color: Colors.grey,
              ),
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: _value(
                    'المباريات',
                    '${report.totalMatches}',
                  ),
                ),
                Expanded(
                  child: _value(
                    'تم تقييمها',
                    '${report.forecastedMatches}',
                  ),
                ),
                Expanded(
                  child: _value(
                    'تم تجاوزها',
                    '${report.skippedMatches}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final metric in report.metrics)
              _metricCard(metric),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الاختبار التاريخي'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _runBacktest,
            icon: const Icon(Icons.refresh),
            tooltip: 'إعادة الاختبار',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'تقييم النموذج على المباريات التاريخية المحفوظة. '
            'يُستخدم فقط سجل المباريات السابقة لكل مباراة قيد التقييم.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'تعذر إجراء الاختبار:\n$_error',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          if (!_loading && _loaded && _results.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'لا توجد بطولة لديها 10 مباريات مكتملة '
                  'على الأقل مع بيانات صالحة.',
                ),
              ),
            ),
          ..._results.map(_competitionCard),
          const SizedBox(height: 12),
          const Text(
            'ملاحظة: هذه نتائج اختبار تاريخي وليست ضماناً '
            'لدقة التوقعات المستقبلية. لا يمكن إثبات التحسن '
            'إلا بمقارنة النموذج مع خط أساس وعلى عينة مستقلة.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
