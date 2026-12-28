
import 'package:sqflite/sqflite.dart';

import 'local_database.dart';
import 'providers/espn_scoreboard_service.dart';

class MatchSyncService {
  MatchSyncService({
    EspnScoreboardService? provider,
    LocalDatabase? localDatabase,
  })  : _provider = provider ?? EspnScoreboardService(),
        _localDatabase = localDatabase ?? LocalDatabase.instance;

  final EspnScoreboardService _provider;
  final LocalDatabase _localDatabase;

  Future<int> syncMatches({DateTime? date}) async {
    final matches = await _provider.fetchMatches(date: date);
    final db = await _localDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();

    return db.transaction((transaction) async {
      var savedCount = 0;

      for (final match in matches) {
        if (match.id.isEmpty ||
            match.homeTeamId.isEmpty ||
            match.awayTeamId.isEmpty ||
            match.homeTeam.isEmpty ||
            match.awayTeam.isEmpty) {
          continue;
        }

        await transaction.insert(
          'teams',
          {
            'id': match.homeTeamId,
            'name': match.homeTeam,
            'country': null,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        await transaction.insert(
          'teams',
          {
            'id': match.awayTeamId,
            'name': match.awayTeam,
            'country': null,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        final competitionId = match.competitionId.trim().isEmpty
            ? null
            : match.competitionId.trim();

        if (competitionId != null) {
          await transaction.insert(
            'competitions',
            {
              'id': competitionId,
              'name': match.competition,
              'country': match.competitionCountry,
              'source': 'ESPN',
              'updated_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        await transaction.insert(
          'matches',
          {
            'id': match.id,
            'competition_id': competitionId,
            'competition_name': match.competition,
            'home_team_id': match.homeTeamId,
            'away_team_id': match.awayTeamId,
            'kickoff_utc': match.kickoffUtc.toUtc().toIso8601String(),
            'status': match.status,
            'home_score': match.homeScore,
            'away_score': match.awayScore,
            'source': 'ESPN',
            'updated_at': now,
            'last_synced_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        savedCount++;
      }

      return savedCount;
    });
  }
}
