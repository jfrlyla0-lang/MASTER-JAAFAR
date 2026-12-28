import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/forecast_settlement_service.dart';

void main() {
  group('Forecast settlement evaluator', () {
    int? evaluate(String market, String selection, int home, int away) {
      return ForecastSettlementService.evaluateSelection(
        market: market,
        selection: selection,
        homeGoals: home,
        awayGoals: away,
      );
    }

    test('evaluates all match result outcomes', () {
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

    test('does not settle unsupported markets', () {
      expect(evaluate('corners', 'over_9.5', 2, 1), isNull);
    });
  });
}
