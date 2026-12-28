
import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/domain/forecast/historical_backtest_service.dart';
import 'package:master_jaafar/domain/forecast/team_strength_estimator.dart';

void main() {
  group('HistoricalBacktestService', () {
    final base = DateTime.utc(2026, 1, 1);

    List<HistoricalMatch> buildMatches() {
      final matches = <HistoricalMatch>[];

      for (var i = 0; i < 8; i++) {
        matches.add(
          HistoricalMatch(
            homeTeamId: 'A',
            awayTeamId: 'B',
            homeGoals: i.isEven ? 2 : 1,
            awayGoals: i.isEven ? 0 : 1,
            playedAt: base.add(Duration(days: i * 7)),
          ),
        );
      }

      matches.add(
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'B',
          homeGoals: 2,
          awayGoals: 1,
          playedAt: base.add(const Duration(days: 70)),
        ),
      );

      return matches;
    }

    test('evaluates matches only after sufficient history', () {
      final report =
          HistoricalBacktestService().run(buildMatches());

      expect(report.totalMatches, 9);
      expect(report.forecastedMatches, greaterThan(0));
      expect(
        report.skippedMatches,
        report.totalMatches - report.forecastedMatches,
      );
      expect(report.metrics.length, 3);

      for (final metric in report.metrics) {
        expect(metric.evaluatedMatches, report.forecastedMatches);
        expect(metric.accuracy, inInclusiveRange(0, 1));
        expect(metric.brierScore, greaterThanOrEqualTo(0));
        expect(metric.logLoss, greaterThanOrEqualTo(0));
      }
    });

    test('future results cannot change an earlier forecast', () {
      final original = buildMatches();

      final baseline = HistoricalBacktestService().run(original);

      final withFuture = [
        ...original,
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'B',
          homeGoals: 9,
          awayGoals: 0,
          playedAt: base.add(const Duration(days: 200)),
        ),
      ];

      final changed = HistoricalBacktestService().run(withFuture);

      expect(
        changed.metrics.first.brierScore,
        closeTo(baseline.metrics.first.brierScore, 1e-12),
      );

      expect(
        changed.metrics.first.logLoss,
        closeTo(baseline.metrics.first.logLoss, 1e-12),
      );
    });

    test('does not forecast invalid matches', () {
      final report = HistoricalBacktestService().run([
        HistoricalMatch(
          homeTeamId: 'A',
          awayTeamId: 'A',
          homeGoals: 1,
          awayGoals: 0,
          playedAt: base,
        ),
      ]);

      expect(report.forecastedMatches, 0);
      expect(report.skippedMatches, 1);
    });
  });
}
