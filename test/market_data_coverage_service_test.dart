import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/market_data_coverage_service.dart';

void main() {
  test('counts corner coverage only when both teams have data', () {
    final result = MarketDataCoverageService.calculate(
      minimumMatches: 1,
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
        {
          'id': 'm2',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h2',
          'away_team_id': 'a2',
        },
      ],
      statistics: [
        {
          'match_id': 'm1',
          'team_id': 'h1',
          'statistic_name': 'wonCorners',
          'numeric_value': 5,
        },
        {
          'match_id': 'm1',
          'team_id': 'a1',
          'statistic_name': 'wonCorners',
          'numeric_value': 3,
        },
        {
          'match_id': 'm2',
          'team_id': 'h2',
          'statistic_name': 'wonCorners',
          'numeric_value': 4,
        },
      ],
    );

    expect(result, hasLength(1));
    expect(result.first.completedMatches, 2);
    expect(result.first.cornerMatches, 1);
    expect(result.first.cornerCoverage, 0.5);
    expect(result.first.cornersReady, true);
  });

  test('does not assume missing card data means zero cards', () {
    final result = MarketDataCoverageService.calculate(
      minimumMatches: 1,
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
      ],
      statistics: const [],
    );

    expect(result.first.cardMatches, 0);
    expect(result.first.cardsReady, false);
  });

  test('does not count card events alone as complete coverage', () {
    final result = MarketDataCoverageService.calculate(
      minimumMatches: 1,
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
      ],
      statistics: const [],
      events: [
        {
          'match_id': 'm1',
          'team_id': 'h1',
          'yellow_card': 1,
          'red_card': 0,
          'event_type': 'Yellow Card',
        },
        {
          'match_id': 'm1',
          'team_id': 'a1',
          'yellow_card': 0,
          'red_card': 1,
          'event_type': 'Red Card',
        },
      ],
    );

    expect(result.first.cardMatches, 0);
    expect(result.first.cardsReady, false);
  });

  test('counts card coverage when both teams have numeric card stats', () {
    final result = MarketDataCoverageService.calculate(
      minimumMatches: 1,
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
      ],
      statistics: [
        {
          'match_id': 'm1',
          'team_id': 'h1',
          'statistic_name': 'yellowCards',
          'numeric_value': 2,
        },
        {
          'match_id': 'm1',
          'team_id': 'a1',
          'statistic_name': 'yellowCards',
          'numeric_value': 1,
        },
      ],
    );

    expect(result.first.cardMatches, 1);
    expect(result.first.cardsReady, true);
  });

  test('does not count statistics without numeric values', () {
    final result = MarketDataCoverageService.calculate(
      minimumMatches: 1,
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league1',
          'competition_name': 'League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
      ],
      statistics: [
        {
          'match_id': 'm1',
          'team_id': 'h1',
          'statistic_name': 'wonCorners',
          'numeric_value': null,
        },
        {
          'match_id': 'm1',
          'team_id': 'a1',
          'statistic_name': 'wonCorners',
          'numeric_value': 4,
        },
      ],
    );

    expect(result.first.cornerMatches, 0);
    expect(result.first.cornersReady, false);
  });

  test('sorts competitions by name', () {
    final result = MarketDataCoverageService.calculate(
      matches: [
        {
          'id': 'm1',
          'competition_id': 'league-b',
          'competition_name': 'Z League',
          'home_team_id': 'h1',
          'away_team_id': 'a1',
        },
        {
          'id': 'm2',
          'competition_id': 'league-a',
          'competition_name': 'A League',
          'home_team_id': 'h2',
          'away_team_id': 'a2',
        },
      ],
      statistics: const [],
    );

    expect(
      result.map((item) => item.competitionName).toList(),
      ['A League', 'Z League'],
    );
  });

  test('rejects invalid minimum match count', () {
    expect(
      () => MarketDataCoverageService.calculate(
        matches: const [],
        statistics: const [],
        minimumMatches: 0,
      ),
      throwsArgumentError,
    );
  });
}
