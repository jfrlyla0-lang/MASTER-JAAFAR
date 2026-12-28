
import 'package:sqflite/sqflite.dart';

import 'local_database.dart';
import '../domain/forecast/match_forecast_engine.dart';
import '../domain/forecast/team_strength_estimator.dart';

class HistoricalMatchForecastService {
  HistoricalMatchForecastService({
    LocalDatabase? database,
    this.maxHistory = 100,
    MatchForecastEngine? engine,
  })  : _database = database ?? LocalDatabase.instance,
        _engine = engine ?? const MatchForecastEngine();

  final LocalDatabase _database;
  final MatchForecastEngine _engine;
  final int maxHistory;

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

  Future<MatchForecast?> predictForMatch(
    String matchId, {
    DateTime? now,
  }) async {
    if (matchId.trim().isEmpty || maxHistory < 1) return null;

    final current = (now ?? DateTime.now()).toUtc();
    final db = await _database.database;

    final fixtures = await db.query(
      'matches',
      where: 'id = ?',
      whereArgs: [matchId],
      limit: 1,
    );

    if (fixtures.isEmpty) return null;

    final fixture = fixtures.first;

    final competitionId = _readString(fixture['competition_id']);
    final homeTeamId = _readString(fixture['home_team_id']);
    final awayTeamId = _readString(fixture['away_team_id']);
    final kickoff = DateTime.tryParse(
      _readString(fixture['kickoff_utc']) ?? '',
    );

    if (competitionId == null ||
        competitionId.isEmpty ||
        homeTeamId == null ||
        homeTeamId.isEmpty ||
        awayTeamId == null ||
        awayTeamId.isEmpty ||
        kickoff == null ||
        homeTeamId == awayTeamId) {
      return null;
    }

    final status = _readString(fixture['status'])?.toUpperCase() ?? '';

    if (_isIneligibleStatus(status) ||
        isCompletedStatus(status) ||
        status.contains('IN_PROGRESS') ||
        status.contains('LIVE')) {
      return null;
    }

    final kickoffUtc = kickoff.toUtc();

    if (!kickoffUtc.isAfter(current)) return null;

    final rows = await db.rawQuery(
      '''
      SELECT home_team_id, away_team_id,
             home_score, away_score, kickoff_utc
      FROM matches
      WHERE competition_id = ?
        AND id != ?
        AND home_score IS NOT NULL
        AND away_score IS NOT NULL
        AND UPPER(TRIM(status)) IN (
          'FINAL',
          'STATUS_FINAL',
          'FULL_TIME',
          'STATUS_FULL_TIME',
          'COMPLETED',
          'STATUS_COMPLETED'
        )
        AND kickoff_utc < ?
      ORDER BY kickoff_utc DESC
      LIMIT ?
      ''',
      [
        competitionId,
        matchId,
        kickoffUtc.toIso8601String(),
        maxHistory,
      ],
    );

    final history = historicalMatchesFromRows(rows);

    return _engine.predict(
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      history: history,
      kickoff: kickoffUtc,
    );
  }

  static List<HistoricalMatch> historicalMatchesFromRows(
    List<Map<String, Object?>> rows,
  ) {
    final result = <HistoricalMatch>[];

    for (final row in rows) {
      final playedAt = DateTime.tryParse(
        _readString(row['kickoff_utc']) ?? '',
      );

      final homeGoals = _readScore(row['home_score']);
      final awayGoals = _readScore(row['away_score']);

      final homeTeamId = _readString(row['home_team_id']);
      final awayTeamId = _readString(row['away_team_id']);

      if (playedAt == null ||
          homeGoals == null ||
          awayGoals == null ||
          homeGoals < 0 ||
          awayGoals < 0 ||
          homeTeamId == null ||
          homeTeamId.isEmpty ||
          awayTeamId == null ||
          awayTeamId.isEmpty ||
          homeTeamId == awayTeamId) {
        continue;
      }

      result.add(
        HistoricalMatch(
          homeTeamId: homeTeamId,
          awayTeamId: awayTeamId,
          homeGoals: homeGoals,
          awayGoals: awayGoals,
          playedAt: playedAt.toUtc(),
        ),
      );
    }

    return result;
  }

  static String? _readString(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int? _readScore(Object? value) {
    if (value is int) return value;

    if (value is num &&
        value.isFinite &&
        value == value.roundToDouble()) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '');
  }

  static bool _isIneligibleStatus(String status) {
    return status.contains('POSTPONED') ||
        status.contains('CANCEL') ||
        status.contains('ABANDON') ||
        status.contains('SUSPEND') ||
        status.contains('DELAY');
  }
}
