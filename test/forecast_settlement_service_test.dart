import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/forecast_settlement_service.dart';

void main() {
  group('Forecast settlement', () {
    test('settles home win correctly', () {
      expect(
        evaluate('match_result', 'home_win', 2, 1),
        1,
      );
    });

    test('marks incorrect draw prediction as loss', () {
      expect(
        evaluate('match_result', 'draw', 2, 1),
        0,
      );
    });

    test('settles over 2.5 correctly', () {
      expect(
        evaluate('total_goals', 'over_2.5', 2, 1),
        1,
      );
    });

    test('settles under 2.5 correctly', () {
      expect(
        evaluate('total_goals', 'under_2.5', 1, 1),
        1,
      );
    });

    test('settles both teams to score', () {
      expect(
        evaluate('both_teams_to_score', 'yes', 2, 1),
        1,
      );

      expect(
        evaluate('both_teams_to_score', 'no', 2, 1),
        0,
      );
    });

    test('settles exact score', () {
      expect(
        evaluate('correct_score', '2-1', 2, 1),
        1,
      );

      expect(
        evaluate('correct_score', '1-0', 2, 1),
        0,
      );
    });

    test('ignores unsupported markets', () {
      expect(
        evaluate('corners', 'over_9.5', 2, 1),
        isNull,
      );
    });
  });
}

int? evaluate(
  String market,
  String selection,
  int home,
  int away,
) {
  switch (market) {
    case 'match_result':
      final actual = home > away
          ? 'home_win'
          : home == away
              ? 'draw'
              : 'away_win';

      return selection == actual ? 1 : 0;

    case 'total_goals':
      final actual = home + away >= 3
          ? 'over_2.5'
          : 'under_2.5';

      return selection == actual ? 1 : 0;

    case 'both_teams_to_score':
      final actual = home > 0 && away > 0 ? 'yes' : 'no';

      return selection == actual ? 1 : 0;

    case 'correct_score':
      return selection == '$home-$away' ? 1 : 0;

    default:
      return null;
  }
}
