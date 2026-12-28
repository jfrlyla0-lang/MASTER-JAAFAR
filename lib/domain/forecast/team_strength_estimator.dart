import 'dart:math';

/// Completed historical match. Supply matches from the same competition.
class HistoricalMatch {
  const HistoricalMatch({
    required this.homeTeamId,
    required this.awayTeamId,
    required this.homeGoals,
    required this.awayGoals,
    required this.playedAt,
  });

  final String homeTeamId;
  final String awayTeamId;
  final int homeGoals;
  final int awayGoals;
  final DateTime playedAt;
}

class TeamStrengthEstimate {
  const TeamStrengthEstimate({
    required this.homeExpectedGoals,
    required this.awayExpectedGoals,
    required this.homeMatches,
    required this.awayMatches,
    required this.leagueHomeAverage,
    required this.leagueAwayAverage,
  });

  final double homeExpectedGoals;
  final double awayExpectedGoals;
  final int homeMatches;
  final int awayMatches;
  final double leagueHomeAverage;
  final double leagueAwayAverage;
}

/// Estimates expected goals from historical attack/defence rates.
/// Future matches are excluded to prevent data leakage.
class TeamStrengthEstimator {
  const TeamStrengthEstimator({
    this.minimumMatches = 5,
    this.halfLifeDays = 180,
    this.priorMatches = 5,
  });

  final int minimumMatches;
  final double halfLifeDays;
  final double priorMatches;

  TeamStrengthEstimate? estimate({
    required String homeTeamId,
    required String awayTeamId,
    required List<HistoricalMatch> history,
    required DateTime before,
  }) {
    if (homeTeamId == awayTeamId ||
        minimumMatches < 1 ||
        halfLifeDays <= 0 ||
        priorMatches < 0) {
      return null;
    }

    final eligible = history.where((m) =>
        m.homeTeamId != m.awayTeamId &&
        m.homeGoals >= 0 &&
        m.awayGoals >= 0 &&
        m.playedAt.isBefore(before) &&
        (m.homeTeamId == homeTeamId ||
            m.awayTeamId == homeTeamId ||
            m.homeTeamId == awayTeamId ||
            m.awayTeamId == awayTeamId)).toList();

    final homeCount = eligible
        .where((m) =>
            m.homeTeamId == homeTeamId ||
            m.awayTeamId == homeTeamId)
        .length;

    final awayCount = eligible
        .where((m) =>
            m.homeTeamId == awayTeamId ||
            m.awayTeamId == awayTeamId)
        .length;

    if (homeCount < minimumMatches ||
        awayCount < minimumMatches) {
      return null;
    }

    final all = history.where((m) =>
        m.homeGoals >= 0 &&
        m.awayGoals >= 0 &&
        m.homeTeamId != m.awayTeamId &&
        m.playedAt.isBefore(before)).toList();

    if (all.isEmpty) return null;

    double weight(HistoricalMatch match) {
      final ageDays =
          max(0, before.difference(match.playedAt).inHours / 24);

      return exp(-log(2) * ageDays / halfLifeDays);
    }

    var homeTotal = 0.0;
    var awayTotal = 0.0;
    var totalWeight = 0.0;

    for (final match in all) {
      final w = weight(match);
      homeTotal += match.homeGoals * w;
      awayTotal += match.awayGoals * w;
      totalWeight += w;
    }

    if (totalWeight <= 0) return null;

    final leagueHome = homeTotal / totalWeight;
    final leagueAway = awayTotal / totalWeight;

    if (leagueHome <= 0 || leagueAway <= 0) {
      return null;
    }

    double teamRate(
      String teamId, {
      required bool scored,
    }) {
      var goals = 0.0;
      var exposure = 0.0;

      for (final match in eligible) {
        final w = weight(match);

        if (match.homeTeamId == teamId) {
          goals +=
              (scored ? match.homeGoals : match.awayGoals) * w;
          exposure += w;
        } else if (match.awayTeamId == teamId) {
          goals +=
              (scored ? match.awayGoals : match.homeGoals) * w;
          exposure += w;
        }
      }

      final baseline = scored ? leagueHome : leagueAway;

      return (goals + baseline * priorMatches) /
          (exposure + priorMatches);
    }

    final homeAttack =
        teamRate(homeTeamId, scored: true) / leagueHome;

    final homeDefence =
        teamRate(homeTeamId, scored: false) / leagueAway;

    final awayAttack =
        teamRate(awayTeamId, scored: true) / leagueAway;

    final awayDefence =
        teamRate(awayTeamId, scored: false) / leagueHome;

    return TeamStrengthEstimate(
      homeExpectedGoals: (leagueHome *
              homeAttack *
              awayDefence)
          .clamp(0.05, 5.0)
          .toDouble(),
      awayExpectedGoals: (leagueAway *
              awayAttack *
              homeDefence)
          .clamp(0.05, 5.0)
          .toDouble(),
      homeMatches: homeCount,
      awayMatches: awayCount,
      leagueHomeAverage: leagueHome,
      leagueAwayAverage: leagueAway,
    );
  }
}
