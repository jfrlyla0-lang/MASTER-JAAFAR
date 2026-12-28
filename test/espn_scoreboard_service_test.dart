import 'package:flutter_test/flutter_test.dart';
import 'package:master_jaafar/data/providers/espn_scoreboard_service.dart';

Map<String, dynamic> sampleEvent({
  String uid = 's:600~l:700~e:12345',
  String status = 'STATUS_FINAL',
}) {
  return {
    'id': '12345',
    'uid': uid,
    'date': '2026-12-28T18:00:00Z',
    'competitions': [
      {
        'id': '12345',
        'altGameNote': 'Test League',
        'status': {
          'type': {'name': status}
        },
        'competitors': [
          {
            'homeAway': 'home',
            'score': '2',
            'team': {'id': '10', 'displayName': 'Home FC'}
          },
          {
            'homeAway': 'away',
            'score': '1',
            'team': {'id': '20', 'displayName': 'Away FC'}
          }
        ]
      }
    ]
  };
}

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
      final match = EspnMatch.fromJson(
        sampleEvent(uid: 's:600~e:12345'),
      );

      expect(match.competitionId, isEmpty);
    });

    test('keeps missing scores null', () {
      final event = sampleEvent(status: 'STATUS_SCHEDULED');
      final competition = (event['competitions'] as List).first
          as Map<String, dynamic>;
      final competitors = competition['competitors'] as List;

      (competitors[0] as Map<String, dynamic>).remove('score');
      (competitors[1] as Map<String, dynamic>).remove('score');

      final match = EspnMatch.fromJson(event);

      expect(match.homeScore, isNull);
      expect(match.awayScore, isNull);
      expect(match.isFinished, isFalse);
    });

    test('rejects events without both teams', () {
      final event = sampleEvent();
      final competition = (event['competitions'] as List).first
          as Map<String, dynamic>;

      competition['competitors'] = [
        {
          'homeAway': 'home',
          'team': {'id': '10', 'displayName': 'Home FC'}
        }
      ];

      expect(
        () => EspnMatch.fromJson(event),
        throwsFormatException,
      );
    });

    test('rejects invalid kickoff dates', () {
      final event = sampleEvent();
      event['date'] = 'not-a-date';

      expect(
        () => EspnMatch.fromJson(event),
        throwsFormatException,
      );
    });
  });
}
