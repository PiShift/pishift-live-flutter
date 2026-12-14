import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';

Map<String, Object?> member(String identity, {String status = 'audience', int? seat, String? hand}) => {
  'identity': identity,
  'status': status,
  'seat': seat,
  'hand_raised_at': hand,
  'invited_at': null,
  'on_stage_at': null,
};

void main() {
  group('StageState', () {
    test('reads the stage from participant attributes', () {
      final state = StageState.from(
        [
          person('me', local: true, hand: '2026-12-20T10:00:05.000Z'),
          person('amina', stage: 'on_stage', seat: 2),
          person('omar', stage: 'invited', seat: 1),
          person('sara', hand: '2026-12-20T10:00:01.000Z'),
          person('host', role: 'host'),
        ],
        seats: 4,
        lockedSeats: [4],
      );

      expect(state.me?.identity, 'me');
      expect(state.handRaised, isTrue);
      expect(state.isOnStage, isFalse);
      expect(state.onStage.map((m) => m.identity), ['amina']);
      expect(state.invited.map((m) => m.identity), ['omar']);
      // Hands in the order they went up, not the room's order.
      expect(state.hands.map((m) => m.identity), ['sara', 'me']);
      expect(state.atSeat(2)?.identity, 'amina');
      expect(state.atSeat(1)?.identity, 'omar');
      expect(state.atSeat(3), isNull);
      expect(state.isLocked(4), isTrue);
      expect(state.firstFreeSeat, 3);
    });

    test('an open stage orders people by seat then room order', () {
      final state = StageState.from([
        person('b', stage: 'on_stage'),
        person('a', stage: 'on_stage', seat: 1),
        person('c', stage: 'on_stage'),
      ]);
      expect(state.onStage.map((m) => m.identity), ['a', 'b', 'c']);
      expect(state.firstFreeSeat, isNull);
    });

    test('members compare by value', () {
      expect(
        StageMember.fromParticipant(person('a', stage: 'on_stage', seat: 1)),
        const StageMember(identity: 'a', name: 'a', status: StageStatus.onStage, seat: 1),
      );
      expect(StageMember.fromJson(member('a', status: 'invited', seat: 3)).status, StageStatus.invited);
    });
  });

  group('PiShiftStage', () {
    late KitRoom kit;
    late List<http.Request> requests;
    late Map<String, http.Response> answers;

    PiShiftStage make() => PiShiftStage(
      room: kit.room,
      token: 'participant-jwt',
      apiUrl: Uri.parse('https://api.live.test'),
      client: MockClient((request) async {
        requests.add(request);
        return answers['${request.method} ${request.url.path}'] ??
            http.Response('{"error":{"code":"not_found","message":"No."}}', 404);
      }),
    );

    setUp(() {
      kit = KitRoom([person('me', name: 'Me', local: true, role: 'viewer'), person('host', role: 'host')]);
      requests = [];
      answers = {};
    });

    test('raises the hand with the participant token and shows it at once', () async {
      answers['POST /api/v1/stage/hand'] = http.Response(
        jsonEncode({'data': member('me', hand: '2026-12-20T10:00:00.000Z')}),
        200,
      );
      final stage = make();
      final raised = <bool>[];
      stage.handRaised.listen(raised.add);

      final me = await stage.raiseHand();
      await settle();

      expect(requests.single.url.toString(), 'https://api.live.test/api/v1/stage/hand');
      expect(requests.single.headers['Authorization'], 'Bearer participant-jwt');
      expect(me.handRaised, isTrue);
      expect(stage.current.handRaised, isTrue);
      expect(stage.current.me?.name, 'Me');
      expect(raised, [true]);

      // The room's attributes catch up, then the hand goes down in the room: the room wins.
      kit.update('me', (p) => person('me', name: 'Me', local: true, role: 'viewer', hand: '2026-12-20T10:00:00.000Z'));
      await settle();
      expect(stage.current.handRaised, isTrue);
      kit.update('me', (p) => person('me', name: 'Me', local: true, role: 'viewer'));
      await settle();
      expect(stage.current.handRaised, isFalse);
      expect(raised, [true, false]);
      await stage.dispose();
    });

    test('lowers the hand, answers invitations and steps down', () async {
      answers['DELETE /api/v1/stage/hand'] = http.Response(jsonEncode({'data': member('me')}), 200);
      answers['POST /api/v1/stage/invitation/accept'] = http.Response(
        jsonEncode({'data': member('me', status: 'on_stage', seat: 2)}),
        200,
      );
      answers['POST /api/v1/stage/invitation/refuse'] = http.Response(jsonEncode({'data': member('me')}), 200);
      answers['POST /api/v1/stage/leave'] = http.Response(jsonEncode({'data': member('me')}), 200);
      final stage = make();

      await stage.lowerHand();
      final accepted = await stage.acceptInvitation();
      expect(accepted.isOnStage, isTrue);
      expect(stage.current.isOnStage, isTrue);
      expect(stage.current.mySeat, 2);
      await stage.leaveStage();
      expect(stage.current.isOnStage, isFalse);
      await stage.refuseInvitation();

      expect(requests.map((r) => '${r.method} ${r.url.path}'), [
        'DELETE /api/v1/stage/hand',
        'POST /api/v1/stage/invitation/accept',
        'POST /api/v1/stage/leave',
        'POST /api/v1/stage/invitation/refuse',
      ]);
      await stage.dispose();
    });

    test('an invitation in the attributes shows as pending, with its seat', () async {
      final stage = make();
      final invitations = <StageMember?>[];
      stage.invitation.listen(invitations.add);

      kit.update('me', (p) => person('me', name: 'Me', local: true, role: 'viewer', stage: 'invited', seat: 3));
      await settle();
      expect(invitations.single?.seat, 3);
      expect(stage.current.isInvited, isTrue);

      kit.update('me', (p) => person('me', name: 'Me', local: true, role: 'viewer', stage: 'on_stage', seat: 3));
      await settle();
      expect(invitations.last, isNull);
      expect(stage.current.isOnStage, isTrue);
      await stage.dispose();
    });

    test('refusals carry the API error code', () async {
      answers['POST /api/v1/stage/invitation/accept'] = http.Response(
        jsonEncode({
          'error': {'code': 'no_invitation', 'message': 'me has no invitation to the stage.'},
        }),
        409,
      );
      final stage = make();
      await expectLater(
        stage.acceptInvitation(),
        throwsA(
          isA<StageException>().having((e) => e.code, 'code', 'no_invitation').having((e) => e.status, 'status', 409),
        ),
      );
      expect(stage.current.isOnStage, isFalse);
      await stage.dispose();
    });

    test('seats come from the stage API and from pishift.stage data messages', () async {
      answers['GET /api/v1/stage'] = http.Response(
        jsonEncode({
          'data': {
            'room': 'audio_1',
            'seats': 6,
            'locked_seats': [5],
            'sources': ['microphone'],
            'on_stage': [],
            'invited': [],
            'hands': [],
          },
        }),
        200,
      );
      final stage = make();
      await stage.refresh();
      expect(stage.current.seats, 6);
      expect(stage.current.lockedSeats, [5]);
      expect(stage.current.sources, ['microphone']);

      kit.data(stageTopic, {
        'type': 'stage',
        'seats': 8,
        'locked_seats': [7, 8],
        'sources': ['microphone'],
      });
      await settle();
      expect(stage.current.seats, 8);
      expect(stage.current.lockedSeats, [7, 8]);

      // Other topics are not the stage's.
      kit.data('quiz', {'type': 'stage', 'seats': 1});
      await settle();
      expect(stage.current.seats, 8);
      await stage.dispose();
    });

    test('the hand queue follows the room for hosts', () async {
      final stage = make();
      final queues = <List<String>>[];
      stage.hands.listen((h) => queues.add(h.map((m) => m.identity).toList()));

      kit.set([
        ...kit.people,
        person('sara', hand: '2026-12-20T10:00:09.000Z'),
        person('omar', hand: '2026-12-20T10:00:02.000Z'),
      ]);
      await settle();
      expect(queues.last, ['omar', 'sara']);
      await stage.dispose();
    });
  });

  group('PiShiftChat', () {
    test('sends over data messages, shows incoming ones with the sender name, and moderates', () async {
      final kit = KitRoom([person('me', name: 'Me', local: true), person('amina', name: 'Amina')]);
      final chat = PiShiftChat(
        kit.room,
        onMessage: (m) => m.text.contains('spam') ? null : m.copyWith(text: m.text.replaceAll('darn', '****')),
      );

      await chat.send('  Salam  ');
      expect(kit.sent.single.$1, chatTopic);
      expect(jsonDecode(kit.sent.single.$2), containsPair('text', 'Salam'));
      expect(chat.current.single.isLocal, isTrue);
      expect(chat.current.single.displayName, 'Me');

      kit.data(chatTopic, {'type': 'chat', 'id': 'x1', 'text': 'darn nice'}, from: 'amina');
      kit.data(chatTopic, {'type': 'chat', 'id': 'x2', 'text': 'buy spam'}, from: 'amina');
      kit.data(chatTopic, {'type': 'chat', 'id': 'x1', 'text': 'again'}, from: 'amina');
      kit.data(chatTopic, {'type': 'chat', 'text': 'no sender'});
      kit.data('other', {'type': 'chat', 'text': 'elsewhere'}, from: 'amina');
      await settle();

      expect(chat.current.map((m) => m.text), ['Salam', '**** nice']);
      expect(chat.current.last.displayName, 'Amina');

      chat.hide('x1');
      expect(chat.current.map((m) => m.text), ['Salam']);
      await chat.send('   ');
      expect(kit.sent, hasLength(1));
      await chat.dispose();
    });
  });
}
