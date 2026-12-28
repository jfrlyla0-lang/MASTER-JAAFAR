import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/forecast_persistence_service.dart';
import 'package:master_jaafar/domain/forecast/match_forecast_engine.dart';
import 'package:master_jaafar/domain/forecast/poisson_model.dart';

void main() {
  final probabilities = const PoissonModel().predict(
    homeExpectedGoals: 1.8,
    awayExpectedGoals: 1.1,
  );

  final forecast = MatchForecast(
    homeTeamId: 'TEAM_A',
    awayTeamId: 'TEAM_B',
    homeExpectedGoals: 1.8,
    awayExpectedGoals: 1.1,
    probabilities: probabilities,
    historyMatches: 12,
  );

  test('creates forecast rows for supported markets', () {
    final rows = ForecastPersistenceService.buildForecastRows(
      matchId: 'MATCH_1',
      forecast: forecast,
      createdAt: '2026-12-01T10:00:00.000Z',
    );

    expect(
      rows.where((r) => r['market'] == 'match_result').length,
      3,
    );

    expect(
      rows.where((r) => r['market'] == 'total_goals').length,
      2,
    );

    expect(
      rows.where((r) => r['market'] == 'both_teams_to_score').length,
      2,
    );

    expect(
      rows.where((r) => r['market'] == 'correct_score').length,
      5,
    );
  });

  test('stores probabilities and input snapshot', () {
    final rows = ForecastPersistenceService.buildForecastRows(
      matchId: 'MATCH_2',
      forecast: forecast,
      createdAt: '2026-12-01T10:00:00.000Z',
    );

    final homeWin = rows.firstWhere(
      (r) =>
          r['market'] == 'match_result' &&
          r['selection'] == 'home_win',
    );

    expect(
      homeWin['probability'],
      probabilities.homeWin,
    );

    final snapshot = jsonDecode(
      homeWin['input_snapshot'] as String,
    ) as Map<String, dynamic>;

    expect(snapshot['home_team_id'], 'TEAM_A');
    expect(snapshot['away_team_id'], 'TEAM_B');
    expect(snapshot['history_matches'], 12);
    expect(snapshot['home_expected_goals'], 1.8);
  });

  test('creates unique IDs and leaves forecasts unsettled', () {
    final rows = ForecastPersistenceService.buildForecastRows(
      matchId: 'MATCH_3',
      forecast: forecast,
      createdAt: '2026-12-01T10:00:00.000Z',
    );

    final ids = rows.map((r) => r['id']).toSet();

    expect(ids.length, rows.length);

    for (final row in rows) {
      expect(row['settled'], 0);
      expect(row['outcome'], isNull);
      expect(row['model_version'], 'team-strength-poisson-v1');
    }
  });
}
