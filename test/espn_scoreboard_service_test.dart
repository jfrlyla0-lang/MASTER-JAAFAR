import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/providers/espn_scoreboard_service.dart';

Map<String, dynamic> sampleEvent({String uid = 's:600~l:700~e:12345', String status = 'STATUS_FINAL'}) => {
  'id': '12345', 'uid': uid, 'date': '2026-12-28T18:00:00Z',
  'competitions': [{
    'id': '12345', 'altGameNote': 'Test League',
    'status': {'type': {'name': status}},
    'competitors': [
      {'homeAway': 'home', 'score': '2', 'team': {'id': '10', 'displayName': 'Home FC'}, 'statistics': [
        {'name': 'wonCorners', 'abbreviation': 'CW', 'displayValue': '5'},
        {'name': 'possessionPct', 'displayValue': '54.2'}
      ]},
      {'homeAway': 'away', 'score': '1', 'team': {'id': '20', 'displayName': 'Away FC'}, 'statistics': [
        {'name': 'wonCorners', 'displayValue': '3'}
      ]}
    ],
    'details': [
      {'type': {'id': '70', 'text': 'Goal'}, 'clock': {'value': 366.0, 'displayValue': "7'"}, 'team': {'id': '10'}, 'scoringPlay': true, 'yellowCard': false, 'redCard': false, 'athletesInvolved': [{'id': '99', 'displayName': 'Player One'}]},
      {'type': {'id': '94', 'text': 'Yellow Card'}, 'clock': {'value': 900.0, 'displayValue': "15'"}, 'team': {'id': '20'}, 'yellowCard': true, 'redCard': false}
    ]
  }]
};

void main() {
  group('EspnMatch.fromJson', () {
    test('parses teams, score, status and league id from event uid', () {
      final match = EspnMatch.fromJson(sampleEvent());
      expect(match.id, '12345');
      expect(match.homeTeamId, '10');
      expect(match.homeTeam, 'Home FC');
      expect(match.awayTeamId, '20');
      expect(match.awayTeam, 'Away FC');
      expect(match.competitionId, '700');
      expect(match.competition, 'Test League');
      expect(match.homeScore, 2);
      expect(match.awayScore, 1);
      expect(match.isFinished, isTrue);
    });

    test('does not use event id as league id when uid has no league', () {
      expect(EspnMatch.fromJson(sampleEvent(uid: 's:600~e:12345')).competitionId, isEmpty);
    });

    test('keeps absent scores, stats and details absent', () {
      final event = sampleEvent(status: 'STATUS_SCHEDULED');
      final competition = (event['competitions'] as List).first as Map<String, dynamic>;
      final competitors = competition['competitors'] as List;
      (competitors[0] as Map<String, dynamic>).remove('score');
      (competitors[1] as Map<String, dynamic>).remove('score');
      competition.remove('details');
      final match = EspnMatch.fromJson(event);
      expect(match.homeScore, isNull);
      expect(match.awayScore, isNull);
      expect(match.statistics, isNotEmpty);
      expect(match.events, isEmpty);
      expect(match.isFinished, isFalse);
    });

    test('parses available team statistics and match events flexibly', () {
      final match = EspnMatch.fromJson(sampleEvent());
      expect(match.statistics.length, 3);
      expect(match.statistics.first.name, 'wonCorners');
      expect(match.statistics.first.numericValue, 5);
      expect(match.statistics[1].numericValue, closeTo(54.2, 0.001));
      expect(match.events.length, 2);
      expect(match.events.first.scoringPlay, isTrue);
      expect(match.events.first.athleteName, 'Player One');
      expect(match.events.last.yellowCard, isTrue);
    });

    test('rejects events without both teams', () {
      final event = sampleEvent();
      final competition = (event['competitions'] as List).first as Map<String, dynamic>;
      competition['competitors'] = [{'homeAway': 'home', 'team': {'id': '10', 'displayName': 'Home FC'}}];
      expect(() => EspnMatch.fromJson(event), throwsFormatException);
    });

    test('rejects invalid kickoff dates', () {
      final event = sampleEvent();
      event['date'] = 'not-a-date';
      expect(() => EspnMatch.fromJson(event), throwsFormatException);
    });
  });
}
