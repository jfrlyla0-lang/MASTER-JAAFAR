import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'local_database.dart';
import '../domain/forecast/match_forecast_engine.dart';

class ForecastPersistenceService {
  ForecastPersistenceService({
    LocalDatabase? localDatabase,
  }) : _localDatabase = localDatabase ?? LocalDatabase.instance;

  final LocalDatabase _localDatabase;

  static const modelVersion = 'team-strength-poisson-v1';

  Future<int> saveForecast({
    required String matchId,
    required MatchForecast forecast,
    DateTime? createdAt,
  }) async {
    final db = await _localDatabase.database;
    final timestamp = (createdAt ?? DateTime.now())
        .toUtc()
        .toIso8601String();

    final rows = buildForecastRows(
      matchId: matchId,
      forecast: forecast,
      createdAt: timestamp,
    );

    var saved = 0;

    await db.transaction((tx) async {
      for (final row in rows) {
        final existing = await tx.query(
          'forecasts',
          columns: ['id'],
          where: '''
            match_id = ?
            AND market = ?
            AND selection = ?
            AND model_version = ?
          ''',
          whereArgs: [
            row['match_id'],
            row['market'],
            row['selection'],
            row['model_version'],
          ],
          limit: 1,
        );

        if (existing.isNotEmpty) continue;

        await tx.insert(
          'forecasts',
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );

        saved++;
      }
    });

    return saved;
  }

  static List<Map<String, Object?>> buildForecastRows({
    required String matchId,
    required MatchForecast forecast,
    required String createdAt,
  }) {
    final p = forecast.probabilities;

    final snapshot = jsonEncode({
      'home_team_id': forecast.homeTeamId,
      'away_team_id': forecast.awayTeamId,
      'home_expected_goals': forecast.homeExpectedGoals,
      'away_expected_goals': forecast.awayExpectedGoals,
      'history_matches': forecast.historyMatches,
      'home_win': p.homeWin,
      'draw': p.draw,
      'away_win': p.awayWin,
      'over_25': p.over25,
      'under_25': p.under25,
      'both_teams_to_score': p.bothTeamsToScore,
      'score_matrix': p.scoreMatrix,
    });

    final rows = <Map<String, Object?>>[];

    void add(String market, String selection, double probability) {
      if (!probability.isFinite ||
          probability < 0 ||
          probability > 1) {
        return;
      }

      final id = [
        matchId,
        market,
        selection,
        modelVersion,
      ].map(Uri.encodeComponent).join('|');

      rows.add({
        'id': id,
        'match_id': matchId,
        'market': market,
        'selection': selection,
        'probability': probability,
        'created_at': createdAt,
        'model_version': modelVersion,
        'input_snapshot': snapshot,
        'settled': 0,
        'outcome': null,
      });
    }

    add('match_result', 'home_win', p.homeWin);
    add('match_result', 'draw', p.draw);
    add('match_result', 'away_win', p.awayWin);

    add('total_goals', 'over_2.5', p.over25);
    add('total_goals', 'under_2.5', p.under25);

    add('both_teams_to_score', 'yes', p.bothTeamsToScore);
    add('both_teams_to_score', 'no', 1 - p.bothTeamsToScore);

    final scores = <Map<String, Object>>[];

    for (var home = 0; home < p.scoreMatrix.length; home++) {
      for (var away = 0;
          away < p.scoreMatrix[home].length;
          away++) {
        scores.add({
          'home': home,
          'away': away,
          'probability': p.scoreMatrix[home][away],
        });
      }
    }

    scores.sort(
      (a, b) => (b['probability'] as double)
          .compareTo(a['probability'] as double),
    );

    for (final score in scores.take(5)) {
      final home = score['home'];
      final away = score['away'];
      final probability = score['probability'] as double;

      add(
        'correct_score',
        '$home-$away',
        probability,
      );
    }

    return rows;
  }
}
