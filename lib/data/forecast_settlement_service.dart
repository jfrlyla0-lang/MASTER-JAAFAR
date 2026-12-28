
import 'local_database.dart';

class ForecastSettlementService {
  ForecastSettlementService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  static bool isCompletedStatus(String status) {
    const completed = {
      'FINAL',
      'STATUS_FINAL',
      'FULL_TIME',
      'STATUS_FULL_TIME',
      'COMPLETED',
      'STATUS_COMPLETED',
    };

    return completed.contains(status.trim().toUpperCase());
  }

  Future<int> settleFinishedMatches() async {
    final db = await _database.database;

    return db.transaction((tx) async {
      final matches = await tx.query(
        'matches',
        columns: ['id', 'status', 'home_score', 'away_score'],
        where: '''
          home_score IS NOT NULL
          AND away_score IS NOT NULL
          AND UPPER(TRIM(status)) IN (
            'FINAL',
            'STATUS_FINAL',
            'FULL_TIME',
            'STATUS_FULL_TIME',
            'COMPLETED',
            'STATUS_COMPLETED'
          )
        ''',
      );

      var settledCount = 0;

      for (final match in matches) {
        final matchId = match['id'] as String;
        final home = match['home_score'];
        final away = match['away_score'];

        if (home is! int || away is! int || home < 0 || away < 0) {
          continue;
        }

        final forecasts = await tx.query(
          'forecasts',
          where: 'match_id = ? AND settled = 0',
          whereArgs: [matchId],
        );

        for (final forecast in forecasts) {
          final outcome = evaluateSelection(
            market: forecast['market'] as String,
            selection: forecast['selection'] as String,
            homeGoals: home,
            awayGoals: away,
          );

          if (outcome == null) continue;

          settledCount += await tx.update(
            'forecasts',
            {'settled': 1, 'outcome': outcome},
            where: 'id = ? AND settled = 0',
            whereArgs: [forecast['id']],
          );
        }
      }

      return settledCount;
    });
  }

  static int? evaluateSelection({
    required String market,
    required String selection,
    required int homeGoals,
    required int awayGoals,
  }) {
    if (homeGoals < 0 || awayGoals < 0) return null;

    switch (market) {
      case 'match_result':
        final actual = homeGoals > awayGoals
            ? 'home_win'
            : homeGoals == awayGoals
                ? 'draw'
                : 'away_win';
        return selection == actual ? 1 : 0;

      case 'total_goals':
        final actual = homeGoals + awayGoals >= 3
            ? 'over_2.5'
            : 'under_2.5';
        return selection == actual ? 1 : 0;

      case 'both_teams_to_score':
        final actual =
            homeGoals > 0 && awayGoals > 0 ? 'yes' : 'no';
        return selection == actual ? 1 : 0;

      case 'correct_score':
        return selection == '$homeGoals-$awayGoals' ? 1 : 0;

      default:
        return null;
    }
  }
}
