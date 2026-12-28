
import 'local_database.dart';

class MarketCoverage {
  const MarketCoverage({
    required this.competitionId,
    required this.competitionName,
    required this.completedMatches,
    required this.cornerMatches,
    required this.cardMatches,
    required this.minimumMatches,
  });

  final String competitionId;
  final String competitionName;
  final int completedMatches;
  final int cornerMatches;
  final int cardMatches;
  final int minimumMatches;

  double get cornerCoverage =>
      completedMatches == 0 ? 0 : cornerMatches / completedMatches;

  double get cardCoverage =>
      completedMatches == 0 ? 0 : cardMatches / completedMatches;

  bool get cornersReady => cornerMatches >= minimumMatches;
  bool get cardsReady => cardMatches >= minimumMatches;
}

class MarketDataCoverageService {
  MarketDataCoverageService({
    LocalDatabase? database,
    this.minimumMatches = 30,
  }) : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;
  final int minimumMatches;

  Future<List<MarketCoverage>> loadCoverage() async {
    if (minimumMatches < 1) {
      throw ArgumentError.value(minimumMatches, 'minimumMatches');
    }

    final db = await _database.database;

    final matches = await db.rawQuery('''
      SELECT id, competition_id, competition_name,
             home_team_id, away_team_id
      FROM matches
      WHERE competition_id IS NOT NULL
        AND home_score IS NOT NULL
        AND away_score IS NOT NULL
        AND (
          UPPER(status) LIKE '%FINAL%'
          OR UPPER(status) LIKE '%FULL_TIME%'
          OR UPPER(status) LIKE '%COMPLETED%'
        )
      ORDER BY competition_id, kickoff_utc
    ''');

    final statistics = await db.query(
      'match_team_statistics',
      columns: [
        'match_id',
        'team_id',
        'statistic_name',
        'numeric_value',
      ],
    );

    final events = await db.query(
      'match_events',
      columns: [
        'match_id',
        'team_id',
        'yellow_card',
        'red_card',
        'event_type',
      ],
    );

    return calculate(
      matches: matches,
      statistics: statistics,
      events: events,
      minimumMatches: minimumMatches,
    );
  }

  static List<MarketCoverage> calculate({
    required List<Map<String, Object?>> matches,
    required List<Map<String, Object?>> statistics,
    required List<Map<String, Object?>> events,
    int minimumMatches = 30,
  }) {
    if (minimumMatches < 1) {
      throw ArgumentError.value(minimumMatches, 'minimumMatches');
    }

    final statsByMatch = <String, Map<String, Set<String>>>{};

    for (final row in statistics) {
      final matchId = _string(row['match_id']);
      final teamId = _string(row['team_id']);
      final name = _normalize(_string(row['statistic_name']) ?? '');

      if (matchId == null ||
          teamId == null ||
          name.isEmpty ||
          row['numeric_value'] is! num) {
        continue;
      }

      final matchStats = statsByMatch.putIfAbsent(
        matchId,
        () => <String, Set<String>>{},
      );

      matchStats.putIfAbsent(teamId, () => <String>{}).add(name);
    }

    final cardTeamsByMatch = <String, Set<String>>{};

    for (final row in events) {
      final matchId = _string(row['match_id']);
      final teamId = _string(row['team_id']);
      if (matchId == null || teamId == null) continue;

      final yellow = _isOne(row['yellow_card']);
      final red = _isOne(row['red_card']);
      final type = _normalize(_string(row['event_type']) ?? '');

      final isCard = yellow ||
          red ||
          type.contains('yellowcard') ||
          type.contains('redcard');

      if (!isCard) continue;

      cardTeamsByMatch
          .putIfAbsent(matchId, () => <String>{})
          .add(teamId);
    }

    final groups = <String, _CoverageAccumulator>{};

    for (final match in matches) {
      final matchId = _string(match['id']);
      final competitionId = _string(match['competition_id']);
      final homeId = _string(match['home_team_id']);
      final awayId = _string(match['away_team_id']);

      if (matchId == null ||
          competitionId == null ||
          homeId == null ||
          awayId == null ||
          homeId == awayId) {
        continue;
      }

      final group = groups.putIfAbsent(
        competitionId,
        () => _CoverageAccumulator(
          competitionId,
          _string(match['competition_name']) ?? '',
        ),
      );

      group.completed++;

      final matchStats = statsByMatch[matchId] ?? const {};
      final homeStats = matchStats[homeId] ?? const <String>{};
      final awayStats = matchStats[awayId] ?? const <String>{};

      if (_hasCornerStat(homeStats) && _hasCornerStat(awayStats)) {
        group.corners++;
      }

      final homeHasCardStats = _hasCardStats(homeStats);
      final awayHasCardStats = _hasCardStats(awayStats);

      final eventTeams = cardTeamsByMatch[matchId] ?? const <String>{};
      final bothHaveCardEvents =
          eventTeams.contains(homeId) && eventTeams.contains(awayId);

      // نعتبر تغطية البطاقات متوفرة فقط إذا ظهر مصدر إحصائي
      // للفريقين أو أحداث بطاقات مسجلة لكليهما.
      if ((homeHasCardStats && awayHasCardStats) ||
          bothHaveCardEvents) {
        group.cards++;
      }
    }

    final result = groups.values.map((group) {
      return MarketCoverage(
        competitionId: group.id,
        competitionName: group.name,
        completedMatches: group.completed,
        cornerMatches: group.corners,
        cardMatches: group.cards,
        minimumMatches: minimumMatches,
      );
    }).toList();

    result.sort((a, b) {
      final nameOrder =
          a.competitionName.compareTo(b.competitionName);
      return nameOrder != 0
          ? nameOrder
          : a.competitionId.compareTo(b.competitionId);
    });

    return result;
  }

  static bool _hasCornerStat(Set<String> names) {
    return names.any((name) =>
        name == 'woncorners' ||
        name == 'corners' ||
        name == 'cornerkicks' ||
        name == 'cornerkickswon');
  }

  static bool _hasCardStats(Set<String> names) {
    final hasYellow = names.any((name) =>
        name == 'yellowcards' ||
        name == 'yellowcard' ||
        name == 'totalyellowcards');

    final hasRed = names.any((name) =>
        name == 'redcards' ||
        name == 'redcard' ||
        name == 'totalredcards');

    return hasYellow || hasRed;
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String? _string(Object? value) {
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }

  static bool _isOne(Object? value) =>
      value == true || value == 1 || value == '1';
}

class _CoverageAccumulator {
  _CoverageAccumulator(this.id, this.name);

  final String id;
  final String name;

  int completed = 0;
  int corners = 0;
  int cards = 0;
}
