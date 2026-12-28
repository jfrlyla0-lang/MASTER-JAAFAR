import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/forecast_metrics_service.dart';

void main() {
  group('Forecast metrics', () {
    test('calculates accuracy, Brier score and log loss', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'match_result', 'home_win', 0.7, 1),
        row('m1', 'match_result', 'draw', 0.2, 0),
        row('m1', 'match_result', 'away_win', 0.1, 0),
        row('m2', 'match_result', 'home_win', 0.2, 0),
        row('m2', 'match_result', 'draw', 0.3, 0),
        row('m2', 'match_result', 'away_win', 0.5, 1),
      ]);

      expect(metrics, hasLength(1));
      expect(metrics.single.settledMatches, 2);
      expect(metrics.single.correctPredictions, 2);
      expect(metrics.single.accuracy, 1);

      final expectedBrier = (
        math.pow(0.7 - 1, 2) +
        math.pow(0.2, 2) +
        math.pow(0.1, 2) +
        math.pow(0.2, 2) +
        math.pow(0.3, 2) +
        math.pow(0.5 - 1, 2)
      ) / 2;

      expect(
        metrics.single.brierScore,
        closeTo(expectedBrier, 1e-10),
      );

      expect(
        metrics.single.logLoss,
        closeTo(-(math.log(0.7) + math.log(0.5)) / 2, 1e-10),
      );
    });

    test('separates markets and model versions', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'match_result', 'home_win', 0.8, 1),
        row('m1', 'match_result', 'draw', 0.1, 0),
        row('m1', 'match_result', 'away_win', 0.1, 0),

        row('m1', 'total_goals', 'over_2.5', 0.6, 1),
        row('m1', 'total_goals', 'under_2.5', 0.4, 0),

        row(
          'm1',
          'match_result',
          'home_win',
          0.8,
          1,
          version: 'another-model',
        ),
        row(
          'm1',
          'match_result',
          'draw',
          0.1,
          0,
          version: 'another-model',
        ),
        row(
          'm1',
          'match_result',
          'away_win',
          0.1,
          0,
          version: 'another-model',
        ),
      ]);

      expect(metrics, hasLength(3));
      expect(
        metrics.map((item) => '${item.market}:${item.modelVersion}').toSet(),
        {
          'match_result:team-strength-poisson-v1',
          'total_goals:team-strength-poisson-v1',
          'match_result:another-model',
        },
      );
    });

    test('counts a correct score anywhere in the top five', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'correct_score', '2-1', 0.30, 0),
        row('m1', 'correct_score', '1-0', 0.25, 1),
        row('m1', 'correct_score', '1-1', 0.20, 0),
        row('m1', 'correct_score', '2-0', 0.15, 0),
        row('m1', 'correct_score', '0-0', 0.10, 0),
      ]);

      expect(metrics, hasLength(1));
      expect(metrics.single.settledMatches, 1);
      expect(metrics.single.correctPredictions, 1);
      expect(metrics.single.accuracy, 1);
      expect(metrics.single.brierScore, isNull);
      expect(metrics.single.logLoss, isNull);
    });

    test('does not count a score outside the top five', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'correct_score', '2-1', 0.30, 0),
        row('m1', 'correct_score', '1-0', 0.25, 0),
        row('m1', 'correct_score', '1-1', 0.20, 0),
        row('m1', 'correct_score', '2-0', 0.15, 0),
        row('m1', 'correct_score', '0-0', 0.10, 0),
      ]);

      expect(metrics, hasLength(1));
      expect(metrics.single.correctPredictions, 0);
      expect(metrics.single.accuracy, 0);
    });

    test('rejects multiple correct-score outcomes', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'correct_score', '2-1', 0.30, 1),
        row('m1', 'correct_score', '1-0', 0.25, 1),
        row('m1', 'correct_score', '1-1', 0.20, 0),
        row('m1', 'correct_score', '2-0', 0.15, 0),
        row('m1', 'correct_score', '0-0', 0.10, 0),
      ]);

      expect(metrics, isEmpty);
    });

    test('ignores incomplete and duplicate market selections', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'match_result', 'home_win', 0.8, 1),
        row('m1', 'match_result', 'draw', 0.2, 0),
        row('m2', 'match_result', 'home_win', 0.8, 1),
        row('m2', 'match_result', 'home_win', 0.7, 1),
        row('m2', 'match_result', 'draw', 0.2, 0),
        row('m2', 'match_result', 'away_win', 0.1, 0),
      ]);

      expect(metrics, isEmpty);
    });

    test('ignores malformed rows and invalid probabilities', () {
      final metrics = ForecastMetricsService.calculate([
        row('m1', 'match_result', 'home_win', 0.8, 1),
        {
          'match_id': 'm1',
          'market': 'match_result',
          'selection': 'draw',
          'probability': 0.2,
          'model_version': 'team-strength-poisson-v1',
          'outcome': null,
        },
        row('m2', 'match_result', 'home_win', 1.2, 1),
      ]);

      expect(metrics, isEmpty);
    });
  });
}

Map<String, Object?> row(
  String matchId,
  String market,
  String selection,
  double probability,
  int outcome, {
  String version = 'team-strength-poisson-v1',
}) {
  return {
    'match_id': matchId,
    'market': market,
    'selection': selection,
    'probability': probability,
    'model_version': version,
    'outcome': outcome,
  };
}
