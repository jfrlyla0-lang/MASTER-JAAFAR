import 'package:sqflite/sqflite.dart';

import 'local_database.dart';

class ForecastSettlementService {
  ForecastSettlementService({
    LocalDatabase? database,
  }) : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  Future<int> settleFinishedMatches() async {
    final db = await _database.database;

    return db.transaction((tx) async {
      final matches = await tx.query(
        'matches',
        columns: [
          'id',
          'status',
          'home_score',
          'away_score',
        ],
        where: '''
          home_score IS NOT NULL
          AND away_score IS NOT NULL
          AND (
            UPPER(status) LIKE '%FINAL%'
            OR UPPER(status) LIKE '%FULL_TIME%'
            OR UPPER(status) LIKE '%COMPLETED%'
          )
        ''',
      );

      var settledCount = 0;

      for (final match in matches) {
        final matchId = match['id'] as String;
        final home = match['home_score'] as int;
        final away = match['away_score'] as int;

        final forecasts = await tx.query(
          'forecasts',
          where: 'match_id = ? AND settled = 0',
          whereArgs: [matchId],
        );

        for (final forecast in forecasts) {
          final market = forecast['market'] as String;
          final selection = forecast['selection'] as String;

          final outcome = _evaluate(
            market: market,
            selection: selection,
            homeGoals: home,
            awayGoals: away,
          );

          if (outcome == null) continue;

          final changed = await tx.update(
            'forecasts',
            {
              'settled': 1,
              'outcome': outcome,
            },
            where: 'id = ? AND settled = 0',
            whereArgs: [forecast['id']],
          );

          if (changed > 0) settledCount++;
        }
      }

      return settledCount;
    });
  }

  static int? _evaluate({
    required String market,
    required String selection,
    required int homeGoals,
    required int awayGoals,
  }) {
    switch (market) {
      case 'match_result':
        final actual = homeGoals > awayGoals
            ? 'home_win'
            : homeGoals == awayGoals
                ? 'draw'
                : 'away_win';

        return selection == actual ? 1 : 0;

      case 'total_goals':
        final over = homeGoals + awayGoals >= 3;
        final actual = over ? 'over_2.5' : 'under_2.5';

        return selection == actual ? 1 : 0;

      case 'both_teams_to_score':
        final yes = homeGoals > 0 && awayGoals > 0;
        final actual = yes ? 'yes' : 'no';

        return selection == actual ? 1 : 0;

      case 'correct_score':
        final actual = '$homeGoals-$awayGoals';

        return selection == actual ? 1 : 0;

      default:
        return null;
    }
  }
}
