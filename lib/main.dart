import 'package:flutter/material.dart';
import 'data/local_database.dart';
import 'data/match_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDatabase.instance.database;
  runApp(const MasterJaafarApp());
}

class MasterJaafarApp extends StatelessWidget {
  const MasterJaafarApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(title: 'MASTER.JAAFAR', debugShowCheckedModeBanner: false, theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF174A36)), useMaterial3: true), home: const DashboardPage());
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final MatchSyncService _syncService = MatchSyncService();
  List<Map<String, Object?>> _matches = [];
  DateTime _selectedDate = DateTime.now();
  bool _loading = false;
  String _message = 'المباريات المحفوظة على الهاتف';
  String? _error;

  @override
  void initState() { super.initState(); _loadSavedMatches(); }

  Future<void> _loadSavedMatches() async {
    final db = await LocalDatabase.instance.database;
    final rows = await db.rawQuery("SELECT matches.id, matches.kickoff_utc, matches.status, matches.home_score, matches.away_score, matches.competition_name, home.name AS home_team, away.name AS away_team, (SELECT COUNT(*) FROM match_team_statistics s WHERE s.match_id = matches.id) AS stat_count, (SELECT COUNT(*) FROM match_events e WHERE e.match_id = matches.id) AS event_count FROM matches INNER JOIN teams AS home ON home.id = matches.home_team_id INNER JOIN teams AS away ON away.id = matches.away_team_id ORDER BY matches.kickoff_utc ASC");
    if (mounted) setState(() => _matches = rows);
  }

  Future<void> _chooseDate() async {
    final chosen = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(2010), lastDate: DateTime(2035), helpText: 'اختر يوم المباريات');
    if (chosen != null && mounted) setState(() => _selectedDate = DateTime(chosen.year, chosen.month, chosen.day));
  }

  String _dateLabel(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _refreshMatches() async {
    if (_loading) return;
    setState(() { _loading = true; _error = null; _message = 'جارٍ الاتصال بمصدر ESPN...'; });
    try {
      final count = await _syncService.syncMatches(date: _selectedDate);
      await _loadSavedMatches();
      if (mounted) setState(() => _message = 'اكتمل التحديث ليوم ${_dateLabel(_selectedDate)}. المباريات المستلمة: $count');
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _message = 'تعذر التحديث. البيانات المحفوظة بقيت كما هي.'; });
    } finally { if (mounted) setState(() => _loading = false); }
  }

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'موعد غير معروف';
    final local = date.toLocal();
    return '${_dateLabel(local)} - ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _score(Map<String, Object?> m) => m['home_score'] == null || m['away_score'] == null ? 'لا توجد نتيجة' : '${m['home_score']} - ${m['away_score']}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('MASTER.JAAFAR')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text('مركز المباريات', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('بيانات المباريات والإحصائيات المتاحة من ESPN، مع حفظ محلي.'),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: _loading ? null : _chooseDate, icon: const Icon(Icons.calendar_month), label: Text('تاريخ المزامنة: ${_dateLabel(_selectedDate)}')),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: _loading ? null : _refreshMatches, icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync), label: Text(_loading ? 'جارٍ التحديث...' : 'مزامنة مباريات هذا اليوم')),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_message))),
      if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: const TextStyle(color: Colors.red))],
      const SizedBox(height: 20),
      Text('المباريات المحفوظة: ${_matches.length}', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 10),
      if (_matches.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('لا توجد مباريات محفوظة بعد. اختر التاريخ ثم ابدأ المزامنة.'))),
      ..._matches.map((m) => Card(child: ListTile(
        title: Text('${m['home_team']} - ${m['away_team']}'),
        subtitle: Text('${m['competition_name']}\n${_formatDate(m['kickoff_utc'])}\nالحالة: ${m['status']}\nإحصائيات الفرق: ${m['stat_count']} | أحداث المباراة: ${m['event_count']}'),
        isThreeLine: true,
        trailing: Text(_score(m), textAlign: TextAlign.center),
      ))),
      const SizedBox(height: 16),
      const Text('الإحصائيات والأحداث تظهر فقط عندما يرسلها ESPN. غيابها لا يُفسّر كصفر، ولا تُنشأ توقعات قبل توفر بيانات كافية واختبارها.'),
    ]),
  );
}
