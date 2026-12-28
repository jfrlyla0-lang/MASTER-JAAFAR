import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/domain/forecast/team_strength_estimator.dart';

void main() {
  final before = DateTime.utc(2026, 12, 1);

  const estimator = TeamStrengthEstimator(
    minimumMatches: 2,
  );

  test('returns null when either team has insufficient history', () {
    final result = estimator.estimate(
      homeTeamId: 'A',
      awayTeamId: 'B',
      before: before,
      history: [
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'C',
          homeGoals: 2,
          awayGoals: 0,
          playedAt: before.subtract(
            const Duration(days: 3),
          ),
        ),
        HistoricalMatch(
          homeTeamId: 'B',
          awayTeamId: 'C',
          homeGoals: 1,
          awayGoals: 1,
          playedAt: before.subtract(
            const Duration(days: 2),
          ),
        ),
      ],
    );

    expect(result, isNull);
  });

  test('estimates expected goals from earlier results only', () {
    final history = <HistoricalMatch>[];

    for (var i = 1; i <= 4; i++) {
      final date = before.subtract(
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

    // Future result must not influence the estimate.
    history.add(
      HistoricalMatch(
        homeTeamId: 'A',
        awayTeamId: 'B',
        homeGoals: 0,
        awayGoals: 0,
        playedAt: before.add(
          const Duration(days: 1),
        ),
      ),
    );

    final result = estimator.estimate(
      homeTeamId: 'A',
      awayTeamId: 'B',
      history: history,
      before: before,
    );

    expect(result, isNotNull);
    expect(result!.homeMatches, 4);
    expect(result.awayMatches, 4);

    expect(
      result.homeExpectedGoals,
      inInclusiveRange(0.05, 5.0),
    );

    expect(
      result.awayExpectedGoals,
      inInclusiveRange(0.05, 5.0),
    );

    expect(
      result.homeExpectedGoals,
      greaterThan(result.awayExpectedGoals),
    );
  });

  test('rejects a fixture where a team plays itself', () {
    final result = estimator.estimate(
      homeTeamId: 'A',
      awayTeamId: 'A',
      history: const [],
      before: before,
    );

    expect(result, isNull);
  });
}
