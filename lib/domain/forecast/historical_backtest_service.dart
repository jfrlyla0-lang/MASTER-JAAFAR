
import 'dart:math' as math;

import 'match_forecast_engine.dart';
import 'team_strength_estimator.dart';

class MarketBacktestMetrics {
  const MarketBacktestMetrics({
    required this.market,
    required this.evaluatedMatches,
    required this.correctPredictions,
    required this.accuracy,
    required this.brierScore,
    required this.logLoss,
  });

  final String market;
  final int evaluatedMatches;
  final int correctPredictions;
  final double accuracy;
  final double brierScore;
  final double logLoss;
}

class HistoricalBacktestReport {
  const HistoricalBacktestReport({
    required this.totalMatches,
    required this.forecastedMatches,
    required this.skippedMatches,
    required this.metrics,
  });

  final int totalMatches;
  final int forecastedMatches;
  final int skippedMatches;
  final List<MarketBacktestMetrics> metrics;
}

class HistoricalBacktestService {
  HistoricalBacktestService({
    MatchForecastEngine? engine,
  }) : _engine = engine ?? const MatchForecastEngine();

  final MatchForecastEngine _engine;

  HistoricalBacktestReport run(
    List<HistoricalMatch> matches, {
    DateTime? evaluateThrough,
  }) {
    final ordered = List<HistoricalMatch>.from(matches)
      ..sort((a, b) => a.playedAt.compareTo(b.playedAt));

    final targets = evaluateThrough == null
        ? ordered
        : ordered
            .where((m) =>
                !m.playedAt.isAfter(evaluateThrough))
            .toList();

    final resultMetrics = <String, _MetricAccumulator>{
      'match_result': _MetricAccumulator('match_result'),
      'total_goals': _MetricAccumulator('total_goals'),
      'both_teams_to_score':
          _MetricAccumulator('both_teams_to_score'),
    };

    var forecasted = 0;

    for (final match in targets) {
      if (!_isValid(match)) continue;

      // Only matches strictly before the target kickoff.
      final history = ordered
          .where((previous) =>
              previous.playedAt.isBefore(match.playedAt))
          .toList();

      final forecast = _engine.predict(
        homeTeamId: match.homeTeamId,
        awayTeamId: match.awayTeamId,
        history: history,
        kickoff: match.playedAt,
      );

      if (forecast == null) continue;

      forecasted++;

      final actualResult = match.homeGoals > match.awayGoals
          ? 0
          : match.homeGoals == match.awayGoals
              ? 1
              : 2;

      resultMetrics['match_result']!.addMulticlass(
        [
          forecast.probabilities.homeWin,
          forecast.probabilities.draw,
          forecast.probabilities.awayWin,
        ],
        actualResult,
      );

      resultMetrics['total_goals']!.addBinary(
        forecast.probabilities.over25,
        match.homeGoals + match.awayGoals >= 3,
      );

      resultMetrics['both_teams_to_score']!.addBinary(
        forecast.probabilities.bothTeamsToScore,
        match.homeGoals > 0 && match.awayGoals > 0,
      );
    }

    return HistoricalBacktestReport(
      totalMatches: targets.length,
      forecastedMatches: forecasted,
      skippedMatches: targets.length - forecasted,
      metrics: resultMetrics.values
          .map((item) => item.build())
          .toList(),
    );
  }

  bool _isValid(HistoricalMatch match) {
    return match.homeTeamId.trim().isNotEmpty &&
        match.awayTeamId.trim().isNotEmpty &&
        match.homeTeamId != match.awayTeamId &&
        match.homeGoals >= 0 &&
        match.awayGoals >= 0;
  }
}

class _MetricAccumulator {
  _MetricAccumulator(this.market);

  final String market;

  int evaluated = 0;
  int correct = 0;
  double brierTotal = 0;
  double logLossTotal = 0;

  void addMulticlass(List<double> probabilities, int actual) {
    if (probabilities.length != 3 ||
        actual < 0 ||
        actual >= 3 ||
        probabilities.any(
          (p) => !p.isFinite || p < 0 || p > 1,
        )) {
      return;
    }

    var brier = 0.0;

    for (var i = 0; i < 3; i++) {
      final expected = i == actual ? 1.0 : 0.0;
      final difference = probabilities[i] - expected;
      brier += difference * difference;
    }

    final predicted = probabilities.indexOf(
      probabilities.reduce((a, b) => a > b ? a : b),
    );

    if (predicted == actual) correct++;

    evaluated++;
    brierTotal += brier;
    logLossTotal -= math.log(
      probabilities[actual].clamp(1e-15, 1.0).toDouble(),
    );
  }

  void addBinary(double probability, bool actual) {
    if (!probability.isFinite ||
        probability < 0 ||
        probability > 1) {
      return;
    }

    final expected = actual ? 1.0 : 0.0;
    final difference = probability - expected;

    if ((probability >= 0.5) == actual) correct++;

    evaluated++;
    brierTotal += difference * difference;

    final actualProbability =
        actual ? probability : 1 - probability;

    logLossTotal -= math.log(
      actualProbability.clamp(1e-15, 1.0).toDouble(),
    );
  }

  MarketBacktestMetrics build() {
    return MarketBacktestMetrics(
      market: market,
      evaluatedMatches: evaluated,
      correctPredictions: correct,
      accuracy: evaluated == 0 ? 0 : correct / evaluated,
      brierScore: evaluated == 0 ? 0 : brierTotal / evaluated,
      logLoss: evaluated == 0 ? 0 : logLossTotal / evaluated,
    );
  }
}
