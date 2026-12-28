
import 'package:flutter/material.dart';

import 'data/forecast_metrics_service.dart';
import 'data/forecast_pipeline_service.dart';
import 'data/local_database.dart';
import 'data/match_sync_service.dart';
import 'data/market_data_coverage_service.dart';
import 'presentation/historical_backtest_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDatabase.instance.database;
  runApp(const MasterJaafarApp());
}

class MasterJaafarApp extends StatelessWidget {
  const MasterJaafarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MASTER.JAAFAR',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF174A36),
        ),
        useMaterial3: true,
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final MatchSyncService _sync = MatchSyncService();
  final ForecastPipelineService _pipeline = ForecastPipelineService();

  DateTime _selectedDate = DateTime.now();

  List<Map<String, Object?>> _savedMatches = [];
  ForecastDashboardData? _data;

  bool _busy = false;
  String _status = 'المباريات المحفوظة على الهاتف';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedMatches();
  }

  Future<void> _loadSavedMatches() async {
    final db = await LocalDatabase.instance.database;

    final rows = await db.rawQuery('''
      SELECT
        m.id,
        m.kickoff_utc,
        m.status,
        m.home_score,
        m.away_score,
        m.competition_name,
        home.name AS home_team,
        away.name AS away_team
      FROM matches m
      INNER JOIN teams home ON home.id = m.home_team_id
      INNER JOIN teams away ON away.id = m.away_team_id
      ORDER BY m.kickoff_utc ASC
    ''');

    if (mounted) {
      setState(() => _savedMatches = rows);
    }
  }

  Future<void> _chooseDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2010),
      lastDate: DateTime(2035),
    );

    if (chosen != null && mounted) {
      setState(() {
        _selectedDate =
            DateTime(chosen.year, chosen.month, chosen.day);
      });
    }
  }

  String _date(DateTime value) {
    final d = value.toLocal();

    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');

    if (date == null) return 'موعد غير معروف';

    final local = date.toLocal();

    return '${_date(local)} - '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _syncAndAnalyze() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = 'جارٍ جلب مباريات ESPN...';
    });

    try {
      final count = await _sync.syncMatches(
        date: _selectedDate,
      );

      if (!mounted) return;

      setState(() {
        _status = 'تم استلام $count مباراة. جارٍ تشغيل التحليل...';
      });

      final result = await _pipeline.refresh();

      await _loadSavedMatches();

      if (!mounted) return;

      setState(() {
        _data = result;
        _status = 'اكتملت الدورة: أضيف '
            '${result.generatedForecasts} اختياراً توقعياً، '
            'وسُوّي ${result.settledSelections} اختياراً.';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _status = 'تعذر التحديث. البيانات المحفوظة بقيت كما هي.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _analyzeSaved() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _status = 'جارٍ تحليل البيانات المحفوظة...';
    });

    try {
      final result = await _pipeline.refresh();

      if (mounted) {
        setState(() {
          _data = result;
          _status = 'اكتمل التحليل. تم تجاوز '
              '${result.skippedMatches} مباراة لعدم كفاية البيانات '
              'أو تعذر تحليلها.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _marketName(String market) {
    return switch (market) {
      'match_result' => 'الفائز',
      'total_goals' => 'مجموع الأهداف',
      'both_teams_to_score' => 'يسجل الفريقان',
      'correct_score' => 'النتيجة الصحيحة',
      _ => market,
    };
  }

  String _selectionName(String market, String selection) {
    if (market == 'match_result') {
      return switch (selection) {
        'home_win' => 'فوز صاحب الأرض',
        'draw' => 'تعادل',
        'away_win' => 'فوز الضيف',
        _ => selection,
      };
    }

    if (market == 'total_goals') {
      return selection == 'over_2.5'
          ? 'أكثر من 2.5'
          : 'أقل من 2.5';
    }

    if (market == 'both_teams_to_score') {
      return selection == 'yes' ? 'نعم' : 'لا';
    }

    return selection;
  }

  Widget _forecastCard(ForecastMatchView match) {
    final groups = <String, List<ForecastSelectionView>>{};

    for (final item in match.selections) {
      groups.putIfAbsent(item.market, () => []).add(item);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${match.homeTeam} × ${match.awayTeam}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${match.competition} • ${_formatDate(match.kickoffUtc)}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
            const Divider(),
            for (final group in groups.entries) ...[
              Text(
                _marketName(group.key),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Wrap(
                spacing: 6,
                children: group.value.map((item) {
                  return Chip(
                    label: Text(
                      '${_selectionName(item.market, item.selection)} '
                      '${(item.probability * 100).toStringAsFixed(1)}%',
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metricCard(ForecastMarketMetrics metric) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _marketName(metric.market),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('المباريات المقيمة: ${metric.settledMatches}'),
            Text(
              'دقة الاختيار الأعلى: '
              '${(metric.accuracy * 100).toStringAsFixed(1)}%',
            ),
            if (metric.brierScore != null)
              Text('Brier: ${metric.brierScore!.toStringAsFixed(4)}'),
            if (metric.logLoss != null)
              Text('Log Loss: ${metric.logLoss!.toStringAsFixed(4)}'),
            const Text(
              'مؤشر وصفي، ولا يكفي وحده لإثبات تحسن النموذج.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverageCard(MarketCoverage coverage) {
    final cornerPercent =
        (coverage.cornerCoverage * 100).toStringAsFixed(1);
    final cardPercent =
        (coverage.cardCoverage * 100).toStringAsFixed(1);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              coverage.competitionName.isEmpty
                  ? coverage.competitionId
                  : coverage.competitionName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'المباريات المكتملة: ${coverage.completedMatches}',
            ),
            const SizedBox(height: 8),
            _coverageRow(
              label: 'بيانات الركنيات',
              available: coverage.cornerMatches,
              total: coverage.completedMatches,
              percent: cornerPercent,
              ready: coverage.cornersReady,
            ),
            const SizedBox(height: 8),
            _coverageRow(
              label: 'بيانات البطاقات',
              available: coverage.cardMatches,
              total: coverage.completedMatches,
              percent: cardPercent,
              ready: coverage.cardsReady,
            ),
            const SizedBox(height: 6),
            Text(
              'الحد الأدنى المطلوب: ${coverage.minimumMatches} مباراة',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverageRow({
    required String label,
    required int available,
    required int total,
    required String percent,
    required bool ready,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              '$available / $total  ($percent%)',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: total == 0
              ? 0.0
              : (available / total).clamp(0.0, 1.0).toDouble(),
        ),
        const SizedBox(height: 3),
        Text(
          ready ? 'التغطية كافية مبدئياً' : 'البيانات غير كافية بعد',
          style: TextStyle(
            fontSize: 11,
            color: ready ? Colors.green : Colors.orange,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    return Scaffold(
      appBar: AppBar(
        title: const Text('MASTER.JAAFAR'),
        actions: [
          IconButton(
            tooltip: 'الاختبار التاريخي',
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const HistoricalBacktestPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'مركز التحليل والتوقعات',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'توقعات محفوظة محلياً وتسوية تلقائية بعد النتيجة النهائية.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _chooseDate,
            icon: const Icon(Icons.calendar_month),
            label: Text('تاريخ المزامنة: ${_date(_selectedDate)}'),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _syncAndAnalyze,
            icon: const Icon(Icons.sync),
            label: const Text('مزامنة ESPN وتشغيل التحليل'),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _busy ? null : _analyzeSaved,
            icon: const Icon(Icons.analytics_outlined),
            label: const Text('تحليل البيانات المحفوظة فقط'),
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_status),
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
            ),
          if (data != null) ...[
            const SizedBox(height: 18),
            Text(
              'التوقعات القادمة (${data.matches.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (data.matches.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'لا توجد توقعات مؤهلة حالياً. '
                    'قد لا تتوفر مباريات قادمة أو سجل تاريخي كافٍ.',
                  ),
                ),
              ),
            ...data.matches.map(_forecastCard),
            const SizedBox(height: 18),
            Text(
              'تغطية بيانات الأسواق (${data.marketCoverage.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'هذا القسم يقيس توفر البيانات التاريخية فقط. '
              'لا يعني أن توقعات الركنيات أو البطاقات أصبحت متاحة.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            if (data.marketCoverage.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'لا توجد بيانات تغطية كافية للبطولات المحفوظة.',
                  ),
                ),
              ),
            ...data.marketCoverage.map(_coverageCard),
            const SizedBox(height: 12),
            Text(
              'مؤشرات الأداء (${data.metrics.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (data.metrics.isEmpty)
              const Text(
                'تظهر المؤشرات بعد تسوية مباريات لها توقعات محفوظة.',
              ),
            ...data.metrics.map(_metricCard),
            Text(
              'مباريات لم يتوفر لها تاريخ كافٍ: '
              '${data.skippedMatches}',
            ),
          ],
          const SizedBox(height: 18),
          Text(
            'المباريات المحفوظة (${_savedMatches.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ..._savedMatches.map((m) {
            return Card(
              child: ListTile(
                title: Text(
                  '${m['home_team']} - ${m['away_team']}',
                ),
                subtitle: Text(
                  '${m['competition_name']}\n'
                  '${_formatDate(m['kickoff_utc'])}\n'
                  'الحالة: ${m['status']}',
                ),
                isThreeLine: true,
                trailing: Text(
                  m['home_score'] == null || m['away_score'] == null
                      ? '—'
                      : '${m['home_score']} - ${m['away_score']}',
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          const Text(
            'الأسواق الحالية: نتيجة المباراة، أكثر أو أقل من 2.5 هدف، '
            'تسجيل الفريقين، وأفضل خمس نتائج صحيحة. '
            'الركنيات والبطاقات لا تظهر كتوقعات قبل توفر بيانات تاريخية '
            'موثوقة ونماذج مختبرة.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
