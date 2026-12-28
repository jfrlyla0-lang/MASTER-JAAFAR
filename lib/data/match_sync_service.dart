import 'package:sqflite/sqflite.dart';
import 'local_database.dart';
import 'providers/espn_scoreboard_service.dart';

class MatchSyncService {
  MatchSyncService({EspnScoreboardService? provider, LocalDatabase? localDatabase}) : _provider = provider ?? EspnScoreboardService(), _localDatabase = localDatabase ?? LocalDatabase.instance;
  final EspnScoreboardService _provider;
  final LocalDatabase _localDatabase;

  Future<int> syncMatches({DateTime? date}) async {
    final matches = await _provider.fetchMatches(date: date);
    final db = await _localDatabase.database;
    final syncedAt = DateTime.now().toUtc().toIso8601String();
    return db.transaction((tx) async {
      var count = 0;
      final seen = <String>{};
      for (final m in matches) {
        if (m.id.isEmpty || m.homeTeamId.isEmpty || m.awayTeamId.isEmpty || m.homeTeamId == m.awayTeamId || !seen.add(m.id)) continue;
        await _upsert(tx, 'teams', m.homeTeamId, {'name': m.homeTeam, 'updated_at': syncedAt, 'country': null});
        await _upsert(tx, 'teams', m.awayTeamId, {'name': m.awayTeam, 'updated_at': syncedAt, 'country': null});
        final competitionId = m.competitionId.isEmpty ? null : m.competitionId;
        if (competitionId != null) await _upsert(tx, 'competitions', competitionId, {'name': m.competition, 'country': m.competitionCountry, 'source': 'ESPN', 'updated_at': syncedAt});
        final values = <String, Object?>{'competition_id': competitionId, 'competition_name': m.competition, 'home_team_id': m.homeTeamId, 'away_team_id': m.awayTeamId, 'kickoff_utc': m.kickoffUtc.toUtc().toIso8601String(), 'status': m.status, 'source': 'ESPN', 'updated_at': syncedAt, 'last_synced_at': syncedAt};
        if (m.homeScore != null) values['home_score'] = m.homeScore;
        if (m.awayScore != null) values['away_score'] = m.awayScore;
        final updated = await tx.update('matches', values, where: 'id = ?', whereArgs: [m.id]);
        if (updated == 0) await tx.insert('matches', {'id': m.id, ...values, 'home_score': m.homeScore, 'away_score': m.awayScore});
        // Missing sections in ESPN responses never erase previously saved observations.
        if (m.statistics.isNotEmpty) {
          await tx.delete('match_team_statistics', where: 'match_id = ?', whereArgs: [m.id]);
          for (final s in m.statistics) {
            await tx.insert('match_team_statistics', {'match_id': m.id, 'team_id': s.teamId, 'statistic_name': s.name, 'display_value': s.displayValue, 'numeric_value': s.numericValue, 'source': 'ESPN', 'updated_at': syncedAt}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
        if (m.events.isNotEmpty) {
          await tx.delete('match_events', where: 'match_id = ?', whereArgs: [m.id]);
          for (final e in m.events) {
            await tx.insert('match_events', {'match_id': m.id, 'event_key': e.eventKey, 'team_id': e.teamId, 'event_type': e.type, 'clock_display': e.clockDisplay, 'clock_seconds': e.clockSeconds, 'athlete_name': e.athleteName, 'yellow_card': e.yellowCard ? 1 : 0, 'red_card': e.redCard ? 1 : 0, 'scoring_play': e.scoringPlay ? 1 : 0, 'source': 'ESPN', 'updated_at': syncedAt}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
        count++;
      }
      return count;
    });
  }

  Future<void> _upsert(DatabaseExecutor tx, String table, String id, Map<String, Object?> values) async {
    final changed = await tx.update(table, values, where: 'id = ?', whereArgs: [id]);
    if (changed == 0) await tx.insert(table, {'id': id, ...values});
  }
}
