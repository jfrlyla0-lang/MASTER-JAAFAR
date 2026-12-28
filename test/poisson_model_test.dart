import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/domain/forecast/poisson_model.dart';

void main() {
  const model = PoissonModel(maxGoals: 10);

  test('1X2 probabilities sum to one', () {
    final result = model.predict(
      homeExpectedGoals: 1.4,
      awayExpectedGoals: 1.1,
    );
    expect(result.homeWin + result.draw + result.awayWin, closeTo(1, 1e-10));
  });

  test('over and under probabilities are complements', () {
    final result = model.predict(
      homeExpectedGoals: 1.6,
      awayExpectedGoals: 1.2,
    );
    expect(result.over25 + result.under25, closeTo(1, 1e-10));
  });

  test('rejects invalid expected goals', () {
    expect(
      () => model.predict(homeExpectedGoals: 0, awayExpectedGoals: 1),
      throwsArgumentError,
    );
  });
}
