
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

    test('evaluates matches after sufficient history', () {
      final matches = buildMatches();

      final report = HistoricalBacktestService().run(
        matches,
        evaluateThrough: matches.last.playedAt,
      );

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

    test('future matches do not change the evaluated sample', () {
      final original = buildMatches();
      final cutoff = original.last.playedAt;

      final baseline = HistoricalBacktestService().run(
        original,
        evaluateThrough: cutoff,
      );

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

      final changed = HistoricalBacktestService().run(
        withFuture,
        evaluateThrough: cutoff,
      );

      expect(changed.totalMatches, baseline.totalMatches);
      expect(changed.forecastedMatches, baseline.forecastedMatches);

      for (var i = 0; i < baseline.metrics.length; i++) {
        expect(
          changed.metrics[i].brierScore,
          closeTo(baseline.metrics[i].brierScore, 1e-12),
        );
        expect(
          changed.metrics[i].logLoss,
          closeTo(baseline.metrics[i].logLoss, 1e-12),
        );
        expect(
          changed.metrics[i].accuracy,
          closeTo(baseline.metrics[i].accuracy, 1e-12),
        );
      }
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
