
import 'dart:convert';
import 'dart:io';

class EspnMatch {
  const EspnMatch({
    required this.id,
    required this.homeTeamId,
    required this.homeTeam,
    required this.awayTeamId,
    required this.awayTeam,
    required this.kickoffUtc,
    required this.status,
    required this.competitionId,
    required this.competition,
    this.competitionCountry,
    this.homeScore,
    this.awayScore,
  });

  final String id;
  final String homeTeamId;
  final String homeTeam;
  final String awayTeamId;
  final String awayTeam;
  final DateTime kickoffUtc;
  final String status;
  final String competitionId;
  final String competition;
  final String? competitionCountry;
  final int? homeScore;
  final int? awayScore;

  bool get isFinished =>
      status == 'STATUS_FULL_TIME' || status == 'STATUS_FINAL';

  factory EspnMatch.fromJson(Map<String, dynamic> json) {
    final competitions = json['competitions'] as List? ?? [];
    final competitionData = competitions.isNotEmpty
        ? _asMap(competitions.first)
        : <String, dynamic>{};

    final competitors = competitionData['competitors'] as List? ?? [];

    Map<String, dynamic>? home;
    Map<String, dynamic>? away;

    for (final item in competitors) {
      final competitor = _asMap(item);

      if (competitor['homeAway'] == 'home') {
        home = competitor;
      } else if (competitor['homeAway'] == 'away') {
        away = competitor;
      }
    }

    if (home == null || away == null) {
      throw const FormatException('Missing team information');
    }

    final homeTeamData = _asMap(home['team']);
    final awayTeamData = _asMap(away['team']);
    final statusInfo = _asMap(competitionData['status']);
    final statusType = _asMap(statusInfo['type']);

    final date = DateTime.tryParse(
      (json['date'] ?? '').toString(),
    );

    if (date == null) {
      throw const FormatException('Invalid match date');
    }

    final league = _asMap(json['league']);
    final season = _asMap(json['season']);

    final competitionId = (
      competitionData['league'] != null
          ? _asMap(competitionData['league'])['id']
          : null
    ) ??
        league['id'] ??
        json['leagueId'] ??
        competitionData['id'];

    final competitionName = league['name'] ??
        competitionData['name'] ??
        competitionData['altGameNote'] ??
        json['name'] ??
        'Unknown competition';

    final country = league['country'] ??
        _asMap(league['countryInfo'])['name'];

    return EspnMatch(
      id: (json['id'] ?? '').toString(),
      homeTeamId: (homeTeamData['id'] ?? '').toString(),
      homeTeam: (homeTeamData['displayName'] ?? '').toString(),
      awayTeamId: (awayTeamData['id'] ?? '').toString(),
      awayTeam: (awayTeamData['displayName'] ?? '').toString(),
      kickoffUtc: date.toUtc(),
      status: (statusType['name'] ?? 'UNKNOWN').toString(),
      competitionId: (competitionId ?? '').toString(),
      competition: competitionName.toString(),
      competitionCountry: country?.toString(),
      homeScore: int.tryParse((home['score'] ?? '').toString()),
      awayScore: int.tryParse((away['score'] ?? '').toString()),
    );
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    return <String, dynamic>{};
  }
}

class EspnScoreboardService {
  static const String _baseUrl =
      'https://site.api.espn.com/apis/site/v2/sports/soccer/all/scoreboard';

  Future<List<EspnMatch>> fetchMatches({
    DateTime? date,
  }) async {
    final selectedDate = date ?? DateTime.now();

    final dateString = '${selectedDate.year.toString().padLeft(4, '0')}'
        '${selectedDate.month.toString().padLeft(2, '0')}'
        '${selectedDate.day.toString().padLeft(2, '0')}';

    final uri = Uri.parse(_baseUrl).replace(
      queryParameters: {'dates': dateString},
    );

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final request = await client.getUrl(uri).timeout(
        const Duration(seconds: 25),
      );

      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );

      final response = await request.close().timeout(
        const Duration(seconds: 25),
      );

      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'ESPN returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid ESPN response');
      }

      final events = decoded['events'];

      if (events is! List) {
        throw const FormatException('Missing events list');
      }

      final matches = <EspnMatch>[];

      for (final event in events) {
        if (event is! Map<String, dynamic>) continue;

        try {
          final match = EspnMatch.fromJson(event);

          if (match.id.isNotEmpty &&
              match.homeTeamId.isNotEmpty &&
              match.awayTeamId.isNotEmpty &&
              match.homeTeam.isNotEmpty &&
              match.awayTeam.isNotEmpty) {
            matches.add(match);
          }
        } on FormatException {
          // Skip incomplete records.
        }
      }

      return matches;
    } finally {
      client.close(force: true);
    }
  }
}
