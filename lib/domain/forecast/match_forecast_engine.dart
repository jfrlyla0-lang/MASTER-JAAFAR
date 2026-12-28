import 'poisson_model.dart';
import 'team_strength_estimator.dart';

class MatchForecast {
  const MatchForecast({
    required this.homeTeamId,
    required this.awayTeamId,
    required this.homeExpectedGoals,
    required this.awayExpectedGoals,
    required this.probabilities,
    required this.historyMatches,
  });

  final String homeTeamId;
  final String awayTeamId;
  final double homeExpectedGoals;
  final double awayExpectedGoals;
  final MatchProbabilities probabilities;
  final int historyMatches;
}

class MatchForecastEngine {
  const MatchForecastEngine({
    this.strengthEstimator = const TeamStrengthEstimator(),
    this.poissonModel = const PoissonModel(),
  });

  final TeamStrengthEstimator strengthEstimator;
  final PoissonModel poissonModel;

  MatchForecast? predict({
    required String homeTeamId,
    required String awayTeamId,
    required List<HistoricalMatch> history,
    required DateTime kickoff,
  }) {
    if (homeTeamId.isEmpty ||
        awayTeamId.isEmpty ||
        homeTeamId == awayTeamId) {
      return null;
    }

    final estimate = strengthEstimator.estimate(
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      history: history,
      before: kickoff,
    );

    if (estimate == null) return null;

    final probabilities = poissonModel.predict(
      homeExpectedGoals: estimate.homeExpectedGoals,
      awayExpectedGoals: estimate.awayExpectedGoals,
    );

    return MatchForecast(
      homeTeamId: homeTeamId,
      awayTeamId: awayTeamId,
      homeExpectedGoals: estimate.homeExpectedGoals,
      awayExpectedGoals: estimate.awayExpectedGoals,
      probabilities: probabilities,
      historyMatches: estimate.homeMatches + estimate.awayMatches,
    );
  }
}
