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

  Future<MatchForecast?> predictForMatch(String matchId) async {
    if (maxHistory < 1) return null;

    final db = await _database.database;

    final fixtures = await db.query(
      'matches',
      where: 'id = ?',
      whereArgs: [matchId],
      limit: 1,
    );

    if (fixtures.isEmpty) return null;

    final fixture = fixtures.first;

    final competitionId = fixture['competition_id'] as String?;
    final homeTeamId = fixture['home_team_id'] as String;
    final awayTeamId = fixture['away_team_id'] as String;
    final kickoff = DateTime.tryParse(
      fixture['kickoff_utc'] as String,
    );

    if (competitionId == null ||
        competitionId.isEmpty ||
        kickoff == null ||
        homeTeamId == awayTeamId) {
      return null;
    }

    final rows = await db.rawQuery(
      '''
      SELECT home_team_id, away_team_id,
             home_score, away_score, kickoff_utc
      FROM matches
      WHERE competition_id = ?
        AND id != ?
        AND home_score IS NOT NULL
        AND away_score IS NOT NULL
        AND kickoff_utc < ?
        AND (
          UPPER(status) LIKE '%FINAL%'
          OR UPPER(status) LIKE '%FULL_TIME%'
          OR UPPER(status) LIKE '%COMPLETED%'
        )
      ORDER BY kickoff_utc DESC
      LIMIT ?
      ''',
      [
        competitionId,
        matchId,
        kickoff.toUtc().toIso8601String(),
        maxHistory,
      ],
    );

    final history = historicalMatchesFromRows(rows);

    return _engine.predict(
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      history: history,
      kickoff: kickoff,
    );
  }

  static List<HistoricalMatch> historicalMatchesFromRows(
    List<Map<String, Object?>> rows,
  ) {
    final result = <HistoricalMatch>[];

    for (final row in rows) {
      final playedAt = DateTime.tryParse(
        row['kickoff_utc'] as String? ?? '',
      );

      final homeGoals = row['home_score'];
      final awayGoals = row['away_score'];

      if (playedAt == null ||
          homeGoals is! int ||
          awayGoals is! int ||
          homeGoals < 0 ||
          awayGoals < 0) {
        continue;
      }

      final homeTeamId = row['home_team_id'] as String?;
      final awayTeamId = row['away_team_id'] as String?;

      if (homeTeamId == null ||
          awayTeamId == null ||
          homeTeamId.isEmpty ||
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
          playedAt: playedAt,
        ),
      );
    }

    return result;
  }
}
