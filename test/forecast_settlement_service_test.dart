
import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/forecast_settlement_service.dart';
import 'package:master_jaafar/data/historical_backtest_repository_service.dart';

void main() {
  group('Completed match status validation', () {
    test('accepts known final statuses', () {
      for (final status in [
        'FINAL',
        'STATUS_FINAL',
        'FULL_TIME',
        'STATUS_FULL_TIME',
        'COMPLETED',
        'STATUS_COMPLETED',
      ]) {
        expect(
          ForecastSettlementService.isCompletedStatus(status),
          isTrue,
          reason: status,
        );

        expect(
          HistoricalBacktestRepositoryService.isCompletedStatus(status),
          isTrue,
          reason: status,
        );
      }
    });

    test('rejects unfinished and ambiguous statuses', () {
      for (final status in [
        'STATUS_SCHEDULED',
        'STATUS_IN_PROGRESS',
        'STATUS_HALFTIME',
        'POSTPONED',
        'CANCELED',
        'ABANDONED',
        'SUSPENDED',
        'NOT_FINAL',
        'PRE_FINAL',
        '',
      ]) {
        expect(
          ForecastSettlementService.isCompletedStatus(status),
          isFalse,
          reason: status,
        );

        expect(
          HistoricalBacktestRepositoryService.isCompletedStatus(status),
          isFalse,
          reason: status,
        );
      }
    });
  });

  group('Forecast settlement evaluator', () {
    int? evaluate(String market, String selection, int home, int away) {
      return ForecastSettlementService.evaluateSelection(
        market: market,
        selection: selection,
        homeGoals: home,
        awayGoals: away,
      );
    }

    test('evaluates match result', () {
      expect(evaluate('match_result', 'home_win', 2, 1), 1);
      expect(evaluate('match_result', 'draw', 1, 1), 1);
      expect(evaluate('match_result', 'away_win', 0, 2), 1);
      expect(evaluate('match_result', 'draw', 2, 1), 0);
    });

    test('evaluates over and under 2.5', () {
      expect(evaluate('total_goals', 'over_2.5', 2, 1), 1);
      expect(evaluate('total_goals', 'under_2.5', 1, 1), 1);
      expect(evaluate('total_goals', 'over_2.5', 1, 1), 0);
    });

    test('evaluates both teams to score', () {
      expect(evaluate('both_teams_to_score', 'yes', 2, 1), 1);
      expect(evaluate('both_teams_to_score', 'no', 1, 0), 1);
      expect(evaluate('both_teams_to_score', 'yes', 1, 0), 0);
    });

    test('evaluates exact score', () {
      expect(evaluate('correct_score', '2-1', 2, 1), 1);
      expect(evaluate('correct_score', '1-0', 2, 1), 0);
    });

    test('rejects unsupported markets and invalid scores', () {
      expect(evaluate('corners', 'over_9.5', 2, 1), isNull);
      expect(evaluate('match_result', 'home_win', -1, 1), isNull);
    });
  });
}
