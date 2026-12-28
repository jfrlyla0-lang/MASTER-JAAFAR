
import '../domain/forecast/historical_backtest_service.dart';
import '../domain/forecast/team_strength_estimator.dart';
import 'local_database.dart';

class CompetitionBacktestResult {
  const CompetitionBacktestResult({
    required this.competitionId,
    required this.competitionName,
    required this.report,
  });

  final String competitionId;
  final String competitionName;
  final HistoricalBacktestReport report;
}

class HistoricalBacktestRepositoryService {
  HistoricalBacktestRepositoryService({
    LocalDatabase? database,
    HistoricalBacktestService? backtest,
  })  : _database = database ?? LocalDatabase.instance,
        _backtest = backtest ?? HistoricalBacktestService();

  final LocalDatabase _database;
  final HistoricalBacktestService _backtest;

  static bool isCompletedStatus(String status) {
    const completed = {
      'FINAL',
      'STATUS_FINAL',
      'FULL_TIME',
      'STATUS_FULL_TIME',
      'COMPLETED',
      'STATUS_COMPLETED',
    };

    return completed.contains(status.trim().toUpperCase());
  }

  Future<List<CompetitionBacktestResult>> runAll({
    DateTime? evaluateThrough,
    int minimumCompetitionMatches = 10,
  }) async {
    if (minimumCompetitionMatches < 1) {
      throw ArgumentError.value(
        minimumCompetitionMatches,
        'minimumCompetitionMatches',
      );
    }

    final db = await _database.database;

    // Read-only: this operation never modifies database records.
    final rows = await db.query(
      'matches',
      columns: [
        'competition_id',
        'competition_name',
        'home_team_id',
        'away_team_id',
        'kickoff_utc',
        'status',
        'home_score',
        'away_score',
      ],
      where: '''
        competition_id IS NOT NULL
        AND TRIM(competition_id) != ''
        AND home_score IS NOT NULL
        AND away_score IS NOT NULL
      ''',
      orderBy: 'competition_id ASC, kickoff_utc ASC',
    );

    final grouped = <String, List<HistoricalMatch>>{};
    final names = <String, String>{};

    for (final row in rows) {
      final status = _stringValue(row['status']);

      if (!isCompletedStatus(status)) continue;

      final competitionId = _stringValue(row['competition_id']);
      final homeTeamId = _stringValue(row['home_team_id']);
      final awayTeamId = _stringValue(row['away_team_id']);
      final competitionName = _stringValue(row['competition_name']);
      final kickoffText = _stringValue(row['kickoff_utc']);

      final homeGoals = _intValue(row['home_score']);
      final awayGoals = _intValue(row['away_score']);
      final kickoff = DateTime.tryParse(kickoffText);

      if (competitionId.isEmpty ||
          homeTeamId.isEmpty ||
          awayTeamId.isEmpty ||
          homeTeamId == awayTeamId ||
          homeGoals == null ||
          awayGoals == null ||
          homeGoals < 0 ||
          awayGoals < 0 ||
          kickoff == null) {
        continue;
      }

      final playedAt = kickoff.toUtc();

      if (evaluateThrough != null &&
          playedAt.isAfter(evaluateThrough.toUtc())) {
        continue;
      }

      grouped.putIfAbsent(
        competitionId,
        () => <HistoricalMatch>[],
      );

      names[competitionId] =
          competitionName.isEmpty ? 'Unknown' : competitionName;

      grouped[competitionId]!.add(
        HistoricalMatch(
          homeTeamId: homeTeamId,
          awayTeamId: awayTeamId,
          homeGoals: homeGoals,
          awayGoals: awayGoals,
          playedAt: playedAt,
        ),
      );
    }

    final results = <CompetitionBacktestResult>[];

    for (final entry in grouped.entries) {
      if (entry.value.length < minimumCompetitionMatches) {
        continue;
      }

      final report = _backtest.run(
        entry.value,
        evaluateThrough: evaluateThrough?.toUtc(),
      );

      results.add(
        CompetitionBacktestResult(
          competitionId: entry.key,
          competitionName: names[entry.key] ?? 'Unknown',
          report: report,
        ),
      );
    }

    results.sort(
      (a, b) => a.competitionName.compareTo(b.competitionName),
    );

    return results;
  }

  String _stringValue(Object? value) =>
      value?.toString().trim() ?? '';

  int? _intValue(Object? value) {
    if (value is int) return value;

    if (value is num && value.isFinite && value == value.round()) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '');
  }
}
