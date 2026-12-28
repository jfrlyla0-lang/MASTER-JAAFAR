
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
    final syncedAt = DateTime.now().toUtc().toIso8601String();

    return db.transaction((transaction) async {
      var savedCount = 0;
      final processedMatchIds = <String>{};

      for (final match in matches) {
        if (match.id.trim().isEmpty ||
            match.homeTeamId.trim().isEmpty ||
            match.awayTeamId.trim().isEmpty ||
            match.homeTeam.trim().isEmpty ||
            match.awayTeam.trim().isEmpty ||
            match.homeTeamId == match.awayTeamId ||
            !processedMatchIds.add(match.id)) {
          continue;
        }

        await _updateOrInsert(
          transaction,
          table: 'teams',
          id: match.homeTeamId,
          values: {
            'name': match.homeTeam,
            'updated_at': syncedAt,
          },
        );

        await _updateOrInsert(
          transaction,
          table: 'teams',
          id: match.awayTeamId,
          values: {
            'name': match.awayTeam,
            'updated_at': syncedAt,
          },
        );

        final competitionId = match.competitionId.trim();
        final normalizedCompetitionId =
            competitionId.isEmpty ? null : competitionId;

        if (normalizedCompetitionId != null) {
          await _updateOrInsert(
            transaction,
            table: 'competitions',
            id: normalizedCompetitionId,
            values: {
              'name': match.competition,
              'country': match.competitionCountry,
              'source': 'ESPN',
              'updated_at': syncedAt,
            },
          );
        }

        final matchValues = <String, Object?>{
          'competition_id': normalizedCompetitionId,
          'competition_name': match.competition,
          'home_team_id': match.homeTeamId,
          'away_team_id': match.awayTeamId,
          'kickoff_utc': match.kickoffUtc.toUtc().toIso8601String(),
          'status': match.status,
          'source': 'ESPN',
          'updated_at': syncedAt,
          'last_synced_at': syncedAt,
        };

        if (match.homeScore != null) {
          matchValues['home_score'] = match.homeScore;
        }
        if (match.awayScore != null) {
          matchValues['away_score'] = match.awayScore;
        }

        final updated = await transaction.update(
          'matches',
          matchValues,
          where: 'id = ?',
          whereArgs: [match.id],
        );

        if (updated == 0) {
          await transaction.insert(
            'matches',
            {
              'id': match.id,
              ...matchValues,
              'home_score': match.homeScore,
              'away_score': match.awayScore,
            },
          );
        }

        savedCount++;
      }

      return savedCount;
    });
  }

  Future<void> _updateOrInsert(
    DatabaseExecutor executor, {
    required String table,
    required String id,
    required Map<String, Object?> values,
  }) async {
    final updated = await executor.update(
      table,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );

    if (updated == 0) {
      await executor.insert(
        table,
        {
          'id': id,
          ...values,
          if (table == 'teams') 'country': null,
        },
      );
    }
  }
}
