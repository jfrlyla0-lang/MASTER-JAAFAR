import 'dart:convert';
import 'dart:io';

class EspnTeamStatistic {
  const EspnTeamStatistic({required this.teamId, required this.name, required this.displayValue, this.numericValue});
  final String teamId;
  final String name;
  final String displayValue;
  final double? numericValue;
}

class EspnMatchEvent {
  const EspnMatchEvent({required this.eventKey, required this.type, required this.teamId, required this.clockDisplay, this.clockSeconds, this.athleteName, this.yellowCard = false, this.redCard = false, this.scoringPlay = false});
  final String eventKey;
  final String type;
  final String teamId;
  final String clockDisplay;
  final double? clockSeconds;
  final String? athleteName;
  final bool yellowCard;
  final bool redCard;
  final bool scoringPlay;
}

class EspnMatch {
  const EspnMatch({required this.id, required this.homeTeamId, required this.homeTeam, required this.awayTeamId, required this.awayTeam, required this.kickoffUtc, required this.status, required this.competitionId, required this.competition, this.competitionCountry, this.homeScore, this.awayScore, this.statistics = const [], this.events = const []});
  final String id, homeTeamId, homeTeam, awayTeamId, awayTeam, status, competitionId, competition;
  final String? competitionCountry;
  final DateTime kickoffUtc;
  final int? homeScore, awayScore;
  final List<EspnTeamStatistic> statistics;
  final List<EspnMatchEvent> events;
  bool get isFinished => status == 'STATUS_FULL_TIME' || status == 'STATUS_FINAL';

  factory EspnMatch.fromJson(Map<String, dynamic> json) {
    final competitions = json['competitions'] is List ? json['competitions'] as List : const [];
    final competitionData = competitions.isNotEmpty ? _asMap(competitions.first) : <String, dynamic>{};
    final competitors = competitionData['competitors'] is List ? competitionData['competitors'] as List : const [];
    Map<String, dynamic>? home, away;
    for (final item in competitors) {
      final c = _asMap(item);
      if (c['homeAway'] == 'home') home = c;
      if (c['homeAway'] == 'away') away = c;
    }
    if (home == null || away == null) throw const FormatException('Missing team information');
    final homeTeamData = _asMap(home['team']), awayTeamData = _asMap(away['team']);
    final statusInfo = _asMap(_asMap(json['status']).isNotEmpty ? json['status'] : competitionData['status']);
    final statusType = _asMap(statusInfo['type']);
    final date = DateTime.tryParse((json['date'] ?? '').toString());
    if (date == null) throw const FormatException('Invalid match date');
    final uid = (json['uid'] ?? '').toString();
    final leagueId = RegExp(r'(?:^|~)l:([^~]+)').firstMatch(uid)?.group(1) ?? '';
    final details = competitionData['details'] is List ? competitionData['details'] as List : const [];
    final events = <EspnMatchEvent>[];
    for (final raw in details) {
      final d = _asMap(raw), type = _asMap(d['type']), clock = _asMap(d['clock']), team = _asMap(d['team']);
      final label = (type['text'] ?? '').toString();
      final teamId = (team['id'] ?? '').toString();
      if (label.isEmpty || teamId.isEmpty) continue;
      final athletes = d['athletesInvolved'] is List ? d['athletesInvolved'] as List : const [];
      final athlete = athletes.isNotEmpty ? _asMap(athletes.first) : <String, dynamic>{};
      final seconds = _number(clock['value']);
      final display = (clock['displayValue'] ?? '').toString();
      final key = '${teamId}_${seconds ?? display}_${type['id'] ?? label}_${athlete['id'] ?? ''}';
      events.add(EspnMatchEvent(eventKey: key, type: label, teamId: teamId, clockDisplay: display, clockSeconds: seconds, athleteName: athlete['displayName']?.toString(), yellowCard: d['yellowCard'] == true, redCard: d['redCard'] == true, scoringPlay: d['scoringPlay'] == true));
    }
    final stats = <EspnTeamStatistic>[];
    for (final side in [home, away]) {
      final teamId = (_asMap(side['team'])['id'] ?? '').toString();
      final rawStats = side['statistics'] is List ? side['statistics'] as List : const [];
      for (final raw in rawStats) {
        final s = _asMap(raw), name = (s['name'] ?? s['abbreviation'] ?? '').toString();
        final display = (s['displayValue'] ?? '').toString();
        if (teamId.isEmpty || name.isEmpty || display.isEmpty) continue;
        stats.add(EspnTeamStatistic(teamId: teamId, name: name, displayValue: display, numericValue: _number(display)));
      }
    }
    return EspnMatch(id: (json['id'] ?? '').toString(), homeTeamId: (homeTeamData['id'] ?? '').toString(), homeTeam: (homeTeamData['displayName'] ?? '').toString(), awayTeamId: (awayTeamData['id'] ?? '').toString(), awayTeam: (awayTeamData['displayName'] ?? '').toString(), kickoffUtc: date.toUtc(), status: (statusType['name'] ?? 'UNKNOWN').toString(), competitionId: leagueId, competition: (competitionData['altGameNote'] ?? _asMap(json['league'])['name'] ?? 'Unknown competition').toString(), homeScore: int.tryParse((home['score'] ?? '').toString()), awayScore: int.tryParse((away['score'] ?? '').toString()), statistics: stats, events: events);
  }

  static Map<String, dynamic> _asMap(dynamic v) => v is Map<String, dynamic> ? v : <String, dynamic>{};
  static double? _number(dynamic v) => double.tryParse(v.toString().replaceAll('%', '').replaceAll(',', '.'));
}

class EspnScoreboardService {
  static const String _baseUrl = 'https://site.api.espn.com/apis/site/v2/sports/soccer/all/scoreboard';

  Future<List<EspnMatch>> fetchMatches({DateTime? date}) async {
    final selected = date ?? DateTime.now();
    final day = DateTime(selected.year, selected.month, selected.day);
    final dateString = '${day.year.toString().padLeft(4, '0')}${day.month.toString().padLeft(2, '0')}${day.day.toString().padLeft(2, '0')}';
    final uri = Uri.parse(_baseUrl).replace(queryParameters: {'dates': dateString, 'limit': '500'});
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 25));
      if (response.statusCode != HttpStatus.ok) throw HttpException('ESPN returned HTTP ${response.statusCode}', uri: uri);
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 25));
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic> || decoded['events'] is! List) throw const FormatException('Invalid ESPN scoreboard response');
      final matches = <EspnMatch>[];
      for (final event in decoded['events'] as List) {
        if (event is! Map<String, dynamic>) continue;
        try {
          final m = EspnMatch.fromJson(event);
          if (m.id.isNotEmpty && m.homeTeamId.isNotEmpty && m.awayTeamId.isNotEmpty && m.homeTeam.isNotEmpty && m.awayTeam.isNotEmpty) matches.add(m);
        } on FormatException { /* Ignore incomplete event records, not the whole date. */ }
      }
      return matches;
    } finally { client.close(force: true); }
  }
}
