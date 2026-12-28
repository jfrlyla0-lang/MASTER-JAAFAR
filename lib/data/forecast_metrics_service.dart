
import 'dart:math' as math;

import 'local_database.dart';

class ForecastMarketMetrics {
  const ForecastMarketMetrics({
    required this.market,
    required this.modelVersion,
    required this.settledMatches,
    required this.correctPredictions,
    required this.accuracy,
    required this.brierScore,
    required this.logLoss,
  });

  final String market;
  final String modelVersion;
  final int settledMatches;
  final int correctPredictions;
  final double accuracy;
  final double? brierScore;
  final double? logLoss;
}

class ForecastMetricsService {
  ForecastMetricsService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  Future<List<ForecastMarketMetrics>> loadMetrics() async {
    final db = await _database.database;
    final rows = await db.query(
      'forecasts',
      columns: [
        'match_id',
        'market',
        'selection',
        'probability',
        'model_version',
        'outcome',
      ],
      where: 'settled = 1 AND outcome IS NOT NULL',
    );

    return calculate(rows);
  }

  static const _expectedSelections = {
    'match_result': {'home_win', 'draw', 'away_win'},
    'total_goals': {'over_2.5', 'under_2.5'},
    'both_teams_to_score': {'yes', 'no'},
  };

  static List<ForecastMarketMetrics> calculate(
    List<Map<String, Object?>> rows,
  ) {
    final groups = <String, List<Map<String, Object?>>>{};

    for (final row in rows) {
      final matchId = row['match_id'];
      final market = row['market'];
      final version = row['model_version'];
      final selection = row['selection'];
      final probability = row['probability'];
      final outcome = row['outcome'];

      if (matchId is! String ||
          market is! String ||
          version is! String ||
          selection is! String ||
          probability is! num ||
          outcome is! num) {
        continue;
      }

      final p = probability.toDouble();
      final o = outcome.toInt();

      if (!p.isFinite ||
          p < 0 ||
          p > 1 ||
          (o != 0 && o != 1)) {
        continue;
      }

      final key = [matchId, market, version].join('\u0000');
      groups.putIfAbsent(key, () => []).add(row);
    }

    final accumulators = <String, _Accumulator>{};

    for (final group in groups.values) {
      if (group.isEmpty) continue;

      final market = group.first['market'] as String;
      final version = group.first['model_version'] as String;

      final selections = <String>{};
      var valid = true;
      var positiveOutcomes = 0;

      for (final row in group) {
        final selection = row['selection'] as String;

        if (!selections.add(selection)) {
          valid = false;
          break;
        }

        if ((row['outcome'] as num).toInt() == 1) {
          positiveOutcomes++;
        }
      }

      if (!valid) continue;

      final expected = _expectedSelections[market];

      if (expected != null) {
        if (selections.length != expected.length ||
            !selections.containsAll(expected) ||
            positiveOutcomes != 1) {
          continue;
        }
      } else if (market == 'correct_score') {
        if (selections.length != 5 || positiveOutcomes > 1) {
          continue;
        }
      } else {
        continue;
      }

      final probabilities = group
          .map((row) => (row['probability'] as num).toDouble())
          .toList();

      final outcomes = group
          .map((row) => (row['outcome'] as num).toInt())
          .toList();

      bool correct;

      if (market == 'correct_score') {
        // Top-5 accuracy: any correct score among the five counts.
        correct = outcomes.any((outcome) => outcome == 1);
      } else {
        final maxProbability =
            probabilities.reduce((a, b) => a > b ? a : b);

        correct = false;

        for (var i = 0; i < group.length; i++) {
          if (probabilities[i] == maxProbability &&
              outcomes[i] == 1) {
            correct = true;
            break;
          }
        }
      }

      final key = '$market\u0000$version';
      final accumulator =
          accumulators.putIfAbsent(
        key,
        () => _Accumulator(market, version),
      );

      accumulator.matches++;
      if (correct) accumulator.correct++;

      // Top-5 exact-score hit rate is not a probability calibration
      // metric, so Brier and LogLoss are intentionally unavailable.
      if (market == 'correct_score') continue;

      var brier = 0.0;
      var actualProbability = 0.0;

      for (var i = 0; i < group.length; i++) {
        final difference = probabilities[i] - outcomes[i];
        brier += difference * difference;

        if (outcomes[i] == 1) {
          actualProbability = probabilities[i];
        }
      }

      accumulator.brierTotal += brier;
      accumulator.logLossTotal -= math.log(
        actualProbability.clamp(1e-15, 1.0).toDouble(),
      );
      accumulator.probabilityMatches++;
    }

    final result = accumulators.values.map((item) {
      return ForecastMarketMetrics(
        market: item.market,
        modelVersion: item.modelVersion,
        settledMatches: item.matches,
        correctPredictions: item.correct,
        accuracy: item.matches == 0 ? 0 : item.correct / item.matches,
        brierScore: item.probabilityMatches == 0
            ? null
            : item.brierTotal / item.probabilityMatches,
        logLoss: item.probabilityMatches == 0
            ? null
            : item.logLossTotal / item.probabilityMatches,
      );
    }).toList();

    result.sort((a, b) {
      final order = a.market.compareTo(b.market);
      return order != 0
          ? order
          : a.modelVersion.compareTo(b.modelVersion);
    });

    return result;
  }
}

class _Accumulator {
  _Accumulator(this.market, this.modelVersion);

  final String market;
  final String modelVersion;

  int matches = 0;
  int correct = 0;
  int probabilityMatches = 0;
  double brierTotal = 0;
  double logLossTotal = 0;
}
