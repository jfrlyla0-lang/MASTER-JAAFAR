
import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/historical_match_forecast_service.dart';

void main() {
  group('HistoricalMatchForecastService', () {
    test('accepts only known completed statuses', () {
      for (final status in [
        'FINAL',
        'STATUS_FINAL',
        'FULL_TIME',
        'STATUS_FULL_TIME',
        'COMPLETED',
        'STATUS_COMPLETED',
      ]) {
        expect(
          HistoricalMatchForecastService.isCompletedStatus(status),
          isTrue,
          reason: status,
        );
      }
    });

    test('rejects ambiguous and unfinished statuses', () {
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
          HistoricalMatchForecastService.isCompletedStatus(status),
          isFalse,
          reason: status,
        );
      }
    });

    test('converts valid database rows into historical matches', () {
      final rows = <Map<String, Object?>>[
        {
          'home_team_id': 'A',
          'away_team_id': 'B',
          'home_score': 2,
          'away_score': 1,
          'kickoff_utc': '2026-11-01T15:00:00.000Z',
        },
        {
          'home_team_id': 'C',
          'away_team_id': 'D',
          'home_score': 0,
          'away_score': 0,
          'kickoff_utc': '2026-11-02T15:00:00.000Z',
        },
      ];

      final result =
          HistoricalMatchForecastService.historicalMatchesFromRows(rows);

      expect(result.length, 2);
      expect(result[0].homeTeamId, 'A');
      expect(result[0].awayTeamId, 'B');
      expect(result[0].homeGoals, 2);
      expect(result[0].awayGoals, 1);
    });

    test('ignores rows with missing scores or invalid teams', () {
      final rows = <Map<String, Object?>>[
        {
          'home_team_id': 'A',
          'away_team_id': 'B',
          'home_score': null,
          'away_score': 1,
          'kickoff_utc': '2026-11-01T15:00:00.000Z',
        },
        {
          'home_team_id': 'C',
          'away_team_id': 'C',
          'home_score': 2,
          'away_score': 0,
          'kickoff_utc': '2026-11-02T15:00:00.000Z',
        },
        {
          'home_team_id': 'D',
          'away_team_id': 'E',
          'home_score': 1,
          'away_score': 0,
          'kickoff_utc': 'invalid-date',
        },
        {
          'home_team_id': 'F',
          'away_team_id': 'G',
          'home_score': -1,
          'away_score': 0,
          'kickoff_utc': '2026-11-03T15:00:00.000Z',
        },
      ];

      final result =
          HistoricalMatchForecastService.historicalMatchesFromRows(rows);

      expect(result, isEmpty);
    });

    test('preserves match dates as UTC instants', () {
      final rows = <Map<String, Object?>>[
        {
          'home_team_id': 'A',
          'away_team_id': 'B',
          'home_score': 1,
          'away_score': 0,
          'kickoff_utc': '2026-11-01T15:00:00.000Z',
        },
      ];

      final result =
          HistoricalMatchForecastService.historicalMatchesFromRows(rows);

      expect(result.single.playedAt.isUtc, isTrue);
    });
  });
}
