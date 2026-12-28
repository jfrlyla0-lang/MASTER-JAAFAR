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
  final MatchSyncService _syncService = MatchSyncService();

  List<Map<String, Object?>> _matches = [];
  bool _loading = false;
  String _message = 'المباريات المحفوظة على الهاتف';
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
        matches.id,
        matches.kickoff_utc,
        matches.status,
        matches.home_score,
        matches.away_score,
        home.name AS home_team,
        away.name AS away_team
      FROM matches
      INNER JOIN teams AS home
        ON home.id = matches.home_team_id
      INNER JOIN teams AS away
        ON away.id = matches.away_team_id
      ORDER BY matches.kickoff_utc ASC
    ''');

    if (!mounted) return;

    setState(() {
      _matches = rows;
    });
  }

  Future<void> _refreshMatches() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _message = 'جارٍ الاتصال بمصدر ESPN...';
    });

    try {
      final count = await _syncService.syncMatches();

      await _loadSavedMatches();

      if (!mounted) return;

      setState(() {
        _message = 'اكتمل التحديث. عدد المباريات المستلمة: $count';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _message = 'تعذر تحديث المباريات. تحقق من الإنترنت وحاول مجدداً.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');

    if (date == null) return 'موعد غير معروف';

    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/${local.year} - $hour:$minute';
  }

  String _score(Map<String, Object?> match) {
    final home = match['home_score'];
    final away = match['away_score'];

    if (home == null || away == null) return 'لم تبدأ / لا توجد نتيجة';

    return '$home - $away';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MASTER.JAAFAR'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'مركز المباريات',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'جلب المباريات من ESPN وحفظها محلياً على الهاتف.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading ? null : _refreshMatches,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(
              _loading ? 'جارٍ التحديث...' : 'تحديث مباريات اليوم',
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_message),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'المباريات المحفوظة: ${_matches.length}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (_matches.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'لا توجد مباريات محفوظة حالياً. '
                  'اضغط تحديث مباريات اليوم لجلب البيانات.',
                ),
              ),
            ),
          ..._matches.map((match) {
            return Card(
              child: ListTile(
                title: Text(
                  '${match['home_team']}  -  ${match['away_team']}',
                ),
                subtitle: Text(
                  '${_formatDate(match['kickoff_utc'])}\n'
                  'الحالة: ${match['status']}',
                ),
                isThreeLine: true,
                trailing: Text(
                  _score(match),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          const Text(
            'ملاحظة: عرض المباريات لا يعني وجود توقعات مؤكدة. '
            'لن نصدر توقعات قبل اكتمال البيانات والتحقق منها.',
          ),
        ],
      ),
    );
  }
}
