import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/domain/forecast/match_forecast_engine.dart';
import 'package:master_jaafar/domain/forecast/team_strength_estimator.dart';

void main() {
  final kickoff = DateTime.utc(2026, 12, 1);

  const engine = MatchForecastEngine(
    strengthEstimator: TeamStrengthEstimator(
      minimumMatches: 2,
    ),
  );

  test('does not predict without sufficient historical matches', () {
    final result = engine.predict(
      homeTeamId: 'A',
      awayTeamId: 'B',
      kickoff: kickoff,
      history: [
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'C',
          homeGoals: 2,
          awayGoals: 0,
          playedAt: kickoff.subtract(
            const Duration(days: 3),
          ),
        ),
      ],
    );

    expect(result, isNull);
  });

  test('generates probabilities when enough history exists', () {
    final history = <HistoricalMatch>[];

    for (var i = 1; i <= 4; i++) {
      final date = kickoff.subtract(
        Duration(days: i * 7),
      );

      history.add(
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'C',
          homeGoals: 3,
          awayGoals: 0,
          playedAt: date,
        ),
      );

      history.add(
        HistoricalMatch(
          homeTeamId: 'D',
          awayTeamId: 'B',
          homeGoals: 0,
          awayGoals: 2,
          playedAt: date,
        ),
      );
    }

    final result = engine.predict(
      homeTeamId: 'A',
      awayTeamId: 'B',
      history: history,
      kickoff: kickoff,
    );

    expect(result, isNotNull);
    expect(result!.homeTeamId, 'A');
    expect(result.awayTeamId, 'B');
    expect(result.historyMatches, 8);

    expect(
      result.homeExpectedGoals,
      inInclusiveRange(0.05, 5.0),
    );

    expect(
      result.awayExpectedGoals,
      inInclusiveRange(0.05, 5.0),
    );

    final probabilities = result.probabilities;

    expect(probabilities.homeWin, inInclusiveRange(0.0, 1.0));
    expect(probabilities.draw, inInclusiveRange(0.0, 1.0));
    expect(probabilities.awayWin, inInclusiveRange(0.0, 1.0));

    expect(
      probabilities.homeWin +
          probabilities.draw +
          probabilities.awayWin,
      closeTo(1.0, 0.000001),
    );
  });

  test('does not predict a team against itself', () {
    final result = engine.predict(
      homeTeamId: 'A',
      awayTeamId: 'A',
      history: const [],
      kickoff: kickoff,
    );

    expect(result, isNull);
  });
}
