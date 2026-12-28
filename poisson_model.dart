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
      throw ArgumentError('Expected goals must be positive finite values.');
    }

    final home = _distribution(homeExpectedGoals);
    final away = _distribution(awayExpectedGoals);
    final matrix = List.generate(
      maxGoals + 1,
      (h) => List.generate(maxGoals + 1, (a) => home[h] * away[a]),
    );

    var homeWin = 0.0;
    var draw = 0.0;
    var awayWin = 0.0;
    var over25 = 0.0;
    var btts = 0.0;

    for (var h = 0; h <= maxGoals; h++) {
      for (var a = 0; a <= maxGoals; a++) {
        final probability = matrix[h][a];
        if (h > a) homeWin += probability;
        if (h == a) draw += probability;
        if (h < a) awayWin += probability;
        if (h + a >= 3) over25 += probability;
        if (h > 0 && a > 0) btts += probability;
      }
    }

    // The finite score grid omits a small tail probability. Normalize 1X2
    // within the represented grid so the three outcomes sum to one.
    final resultMass = homeWin + draw + awayWin;
    return MatchProbabilities(
      homeWin: homeWin / resultMass,
      draw: draw / resultMass,
      awayWin: awayWin / resultMass,
      over25: over25,
      under25: 1 - over25,
      bothTeamsToScore: btts,
      scoreMatrix: matrix,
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
