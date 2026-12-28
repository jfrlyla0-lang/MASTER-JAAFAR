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
        AND TRIM(competition_id) != ''
        AND home_score IS NOT NULL
        AND away_score IS NOT NULL
        AND UPPER(TRIM(status)) IN (
          'FINAL',
          'STATUS_FINAL',
          'FULL_TIME',
          'STATUS_FULL_TIME',
          'COMPLETED',
          'STATUS_COMPLETED'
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

    return calculate(
      matches: matches,
      statistics: statistics,
      minimumMatches: minimumMatches,
    );
  }

  static List<MarketCoverage> calculate({
    required List<Map<String, Object?>> matches,
    required List<Map<String, Object?>> statistics,
    List<Map<String, Object?>> events = const [],
    int minimumMatches = 30,
  }) {
    if (minimumMatches < 1) {
      throw ArgumentError.value(minimumMatches, 'minimumMatches');
    }

    final statsByMatch = <String, Map<String, Map<String, double>>>{};

    for (final row in statistics) {
      final matchId = _string(row['match_id']);
      final teamId = _string(row['team_id']);
      final name = _normalize(_string(row['statistic_name']) ?? '');
      final rawValue = row['numeric_value'];

      if (matchId == null ||
          teamId == null ||
          name.isEmpty ||
          rawValue is! num ||
          !rawValue.isFinite ||
          rawValue < 0) {
        continue;
      }

      statsByMatch
          .putIfAbsent(matchId, () => <String, Map<String, double>>{})
          .putIfAbsent(teamId, () => <String, double>{})[name] =
          rawValue.toDouble();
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
      final homeStats = matchStats[homeId] ?? const <String, double>{};
      final awayStats = matchStats[awayId] ?? const <String, double>{};

      if (_hasCornerStat(homeStats) && _hasCornerStat(awayStats)) {
        group.corners++;
      }

      if (_hasCardStats(homeStats) && _hasCardStats(awayStats)) {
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
      final order = a.competitionName.compareTo(b.competitionName);
      return order != 0
          ? order
          : a.competitionId.compareTo(b.competitionId);
    });

    return result;
  }

  static bool _hasCornerStat(Map<String, double> stats) {
    return stats.keys.any((name) =>
        name == 'woncorners' ||
        name == 'corners' ||
        name == 'cornerkicks' ||
        name == 'cornerkickswon');
  }

  static bool _hasCardStats(Map<String, double> stats) {
    return stats.keys.any((name) =>
        name == 'yellowcards' ||
        name == 'yellowcard' ||
        name == 'totalyellowcards' ||
        name == 'redcards' ||
        name == 'redcard' ||
        name == 'totalredcards');
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String? _string(Object? value) {
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }
}

class _CoverageAccumulator {
  _CoverageAccumulator(this.id, this.name);

  final String id;
  final String name;

  int completed = 0;
  int corners = 0;
  int cards = 0;
}
