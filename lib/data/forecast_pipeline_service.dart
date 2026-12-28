
import 'local_database.dart';
import 'historical_match_forecast_service.dart';
import 'forecast_persistence_service.dart';
import 'forecast_settlement_service.dart';
import 'forecast_metrics_service.dart';
import 'market_data_coverage_service.dart';

class ForecastSelectionView {
  const ForecastSelectionView({
    required this.market,
    required this.selection,
    required this.probability,
  });

  final String market;
  final String selection;
  final double probability;
}

class ForecastMatchView {
  const ForecastMatchView({
    required this.matchId,
    required this.homeTeam,
    required this.awayTeam,
    required this.competition,
    required this.kickoffUtc,
    required this.selections,
  });

  final String matchId;
  final String homeTeam;
  final String awayTeam;
  final String competition;
  final DateTime kickoffUtc;
  final List<ForecastSelectionView> selections;
}

class ForecastDashboardData {
  const ForecastDashboardData({
    required this.matches,
    required this.metrics,
    required this.marketCoverage,
    required this.generatedForecasts,
    required this.settledSelections,
    required this.skippedMatches,
  });

  final List<ForecastMatchView> matches;
  final List<ForecastMarketMetrics> metrics;
  final List<MarketCoverage> marketCoverage;
  final int generatedForecasts;
  final int settledSelections;
  final int skippedMatches;
}

class ForecastPipelineService {
  ForecastPipelineService({
    LocalDatabase? database,
    HistoricalMatchForecastService? historicalForecasts,
    ForecastPersistenceService? persistence,
    ForecastSettlementService? settlement,
    ForecastMetricsService? metrics,
    MarketDataCoverageService? coverage,
  })  : _database = database ?? LocalDatabase.instance,
        _historicalForecasts =
            historicalForecasts ?? HistoricalMatchForecastService(),
        _persistence = persistence ?? ForecastPersistenceService(),
        _settlement = settlement ?? ForecastSettlementService(),
        _metrics = metrics ?? ForecastMetricsService(),
        _coverage = coverage ?? MarketDataCoverageService();

  final LocalDatabase _database;
  final HistoricalMatchForecastService _historicalForecasts;
  final ForecastPersistenceService _persistence;
  final ForecastSettlementService _settlement;
  final ForecastMetricsService _metrics;
  final MarketDataCoverageService _coverage;

  static const String _eligibleStatusSql = '''
    UPPER(COALESCE(status, '')) NOT LIKE '%POSTPONED%'
    AND UPPER(COALESCE(status, '')) NOT LIKE '%CANCEL%'
    AND UPPER(COALESCE(status, '')) NOT LIKE '%ABANDON%'
    AND UPPER(COALESCE(status, '')) NOT LIKE '%SUSPEND%'
    AND UPPER(COALESCE(status, '')) NOT LIKE '%DELAY%'
    AND UPPER(COALESCE(status, '')) NOT LIKE '%CANCELED%'
  ''';

  Future<ForecastDashboardData> refresh({DateTime? now}) async {
    final current = (now ?? DateTime.now()).toUtc();
    final db = await _database.database;

    final settled = await _settlement.settleFinishedMatches();

    final fixtures = await db.query(
      'matches',
      columns: ['id'],
      where: '''
        kickoff_utc > ?
        AND competition_id IS NOT NULL
        AND home_score IS NULL
        AND away_score IS NULL
        AND ($_eligibleStatusSql)
      ''',
      whereArgs: [current.toIso8601String()],
      orderBy: 'kickoff_utc ASC',
      limit: 250,
    );

    var generated = 0;
    var skipped = 0;

    for (final fixture in fixtures) {
      final matchId = fixture['id']?.toString() ?? '';

      if (matchId.isEmpty) {
        skipped++;
        continue;
      }

      try {
        final forecast =
            await _historicalForecasts.predictForMatch(
          matchId,
          now: current,
        );

        if (forecast == null) {
          skipped++;
          continue;
        }

        generated += await _persistence.saveForecast(
          matchId: matchId,
          forecast: forecast,
          createdAt: current,
        );
      } catch (_) {
        skipped++;
      }
    }

    final rows = await db.rawQuery(
      '''
      SELECT
        m.id AS match_id,
        m.kickoff_utc,
        m.competition_name,
        home.name AS home_team,
        away.name AS away_team,
        f.market,
        f.selection,
        f.probability
      FROM forecasts f
      INNER JOIN matches m ON m.id = f.match_id
      INNER JOIN teams home ON home.id = m.home_team_id
      INNER JOIN teams away ON away.id = m.away_team_id
      WHERE f.model_version = ?
        AND m.kickoff_utc > ?
        AND m.home_score IS NULL
        AND m.away_score IS NULL
        AND ($_eligibleStatusSql)
      ORDER BY m.kickoff_utc ASC, f.market ASC, f.probability DESC
      ''',
      [
        ForecastPersistenceService.modelVersion,
        current.toIso8601String(),
      ],
    );

    final grouped = <String, List<Map<String, Object?>>>{};

    for (final row in rows) {
      final id = row['match_id']?.toString() ?? '';
      if (id.isEmpty) continue;
      grouped.putIfAbsent(id, () => []).add(row);
    }

    final views = <ForecastMatchView>[];

    for (final entry in grouped.entries) {
      final first = entry.value.first;

      final kickoff = DateTime.tryParse(
        first['kickoff_utc']?.toString() ?? '',
      );

      if (kickoff == null || !kickoff.isAfter(current)) continue;

      final selections = <ForecastSelectionView>[];

      for (final row in entry.value) {
        final raw = row['probability'];
        if (raw is! num) continue;

        final probability = raw.toDouble();

        if (!probability.isFinite ||
            probability < 0 ||
            probability > 1) {
          continue;
        }

        selections.add(
          ForecastSelectionView(
            market: row['market']?.toString() ?? '',
            selection: row['selection']?.toString() ?? '',
            probability: probability,
          ),
        );
      }

      if (selections.isEmpty) continue;

      views.add(
        ForecastMatchView(
          matchId: entry.key,
          homeTeam: first['home_team']?.toString() ?? 'Home',
          awayTeam: first['away_team']?.toString() ?? 'Away',
          competition: first['competition_name']?.toString() ?? '',
          kickoffUtc: kickoff,
          selections: selections,
        ),
      );
    }

    final coverage = await _coverage.loadCoverage();
    final metrics = await _metrics.loadMetrics();

    return ForecastDashboardData(
      matches: views,
      metrics: metrics,
      marketCoverage: coverage,
      generatedForecasts: generated,
      settledSelections: settled,
      skippedMatches: skipped,
    );
  }
}
