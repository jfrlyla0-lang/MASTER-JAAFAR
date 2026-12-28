import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/domain/forecast/poisson_model.dart';

void main() {
  const model = PoissonModel(maxGoals: 10);

  test('1X2 probabilities sum to one', () {
    final result = model.predict(
      homeExpectedGoals: 1.4,
      awayExpectedGoals: 1.1,
    );

    expect(
      result.homeWin + result.draw + result.awayWin,
      closeTo(1, 1e-10),
    );
  });

  test('over and under probabilities are complements', () {
    final result = model.predict(
      homeExpectedGoals: 1.6,
      awayExpectedGoals: 1.2,
    );

    expect(result.over25 + result.under25, closeTo(1, 1e-10));
  });

  test('score matrix is normalized', () {
    final result = model.predict(
      homeExpectedGoals: 2.1,
      awayExpectedGoals: 1.3,
    );

    final total = result.scoreMatrix
        .expand((row) => row)
        .fold<double>(0, (sum, value) => sum + value);

    expect(total, closeTo(1, 1e-10));
  });

  test('all market probabilities are valid', () {
    final result = model.predict(
      homeExpectedGoals: 1.8,
      awayExpectedGoals: 0.9,
    );

    for (final probability in [
      result.homeWin,
      result.draw,
      result.awayWin,
      result.over25,
      result.under25,
      result.bothTeamsToScore,
    ]) {
      expect(probability, inInclusiveRange(0, 1));
    }
  });

  test('rejects invalid expected goals', () {
    expect(
      () => model.predict(
        homeExpectedGoals: 0,
        awayExpectedGoals: 1,
      ),
      throwsArgumentError,
    );
  });
}
