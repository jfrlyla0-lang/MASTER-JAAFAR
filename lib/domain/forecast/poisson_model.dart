import 'dart:math';

class MatchProbabilities {
  const MatchProbabilities({
    required this.homeWin,
    required this.draw,
    required this.awayWin,
    required this.over25,
    required this.under25,
    required this.bothTeamsToScore,
    required this.scoreMatrix,
  });

  final double homeWin;
  final double draw;
  final double awayWin;
  final double over25;
  final double under25;
  final double bothTeamsToScore;
  final List<List<double>> scoreMatrix;
}

class PoissonModel {
  const PoissonModel({this.maxGoals = 10});

  final int maxGoals;

  MatchProbabilities predict({
    required double homeExpectedGoals,
    required double awayExpectedGoals,
  }) {
    if (!homeExpectedGoals.isFinite ||
        !awayExpectedGoals.isFinite ||
        homeExpectedGoals <= 0 ||
        awayExpectedGoals <= 0 ||
        maxGoals < 4) {
      throw ArgumentError(
        'Expected goals must be positive finite values.',
      );
    }

    final home = _distribution(homeExpectedGoals);
    final away = _distribution(awayExpectedGoals);

    final matrix = List.generate(
      maxGoals + 1,
      (h) => List.generate(
        maxGoals + 1,
        (a) => home[h] * away[a],
      ),
    );

    var totalMass = 0.0;

    for (final row in matrix) {
      for (final probability in row) {
        totalMass += probability;
      }
    }

    if (!totalMass.isFinite || totalMass <= 0) {
      throw StateError('Unable to normalize score probabilities.');
    }

    var homeWin = 0.0;
    var draw = 0.0;
    var awayWin = 0.0;
    var over25 = 0.0;
    var btts = 0.0;

    final normalizedMatrix = List.generate(
      maxGoals + 1,
      (h) => List.generate(
        maxGoals + 1,
        (a) {
          final probability = matrix[h][a] / totalMass;

          if (h > a) homeWin += probability;
          if (h == a) draw += probability;
          if (h < a) awayWin += probability;
          if (h + a >= 3) over25 += probability;
          if (h > 0 && a > 0) btts += probability;

          return probability;
        },
      ),
    );

    return MatchProbabilities(
      homeWin: homeWin,
      draw: draw,
      awayWin: awayWin,
      over25: over25,
      under25: 1 - over25,
      bothTeamsToScore: btts,
      scoreMatrix: normalizedMatrix,
    );
  }

  List<double> _distribution(double lambda) {
    final values = List<double>.filled(maxGoals + 1, 0);
    values[0] = exp(-lambda);

    for (var goals = 1; goals <= maxGoals; goals++) {
      values[goals] = values[goals - 1] * lambda / goals;
    }

    return values;
  }
}
