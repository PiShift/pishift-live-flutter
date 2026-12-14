import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';
import 'support/kit_harness.dart';

const _hand = '2026-12-20T10:00:00.000Z';

Map<String, Object?> _stage({int seats = 4, List<int> locked = const [4]}) => {
  'room': 'audio_1',
  'seats': seats,
  'locked_seats': locked,
  'sources': ['microphone'],
  'on_stage': [],
  'invited': [],
  'hands': [],
};

void main() {
  late KitRoom kit;
  late FakeStageApi api;
  final calls = <String>[];
  var left = 0;

  setUp(() {
    calls.clear();
    left = 0;
    api = FakeStageApi()..answers['GET /api/v1/stage'] = _stage();
  });

  PiShiftAudioRoomHostActions actions() => PiShiftAudioRoomHostActions(
    onBringUp: (id, seat) async => calls.add('bring $id ${seat ?? '-'}'),
    onInvite: (id, seat) async => calls.add('invite $id ${seat ?? '-'}'),
    onSendBack: (id) async => calls.add('send-back $id'),
    onMute: (id) async => calls.add('mute $id'),
    onLockSeat: (seat, locked) async => calls.add('${locked ? 'lock' : 'unlock'} $seat'),
    onLowerHand: (id) async => calls.add('lower $id'),
  );

  Widget screen({PiShiftAudioRoomTexts? texts}) => PiShiftAudioRoomScreen(
    room: kit.room,
    stage: api.stageFor(kit),
    title: 'Evening reading circle',
    hostActions: actions(),
    texts: texts,
    onLeave: () => left++,
  );

  group('host', () {
    setUp(() {
      kit = KitRoom([
        person('host', name: 'Amina', role: 'host', local: true, mic: true, canPublish: true, speaking: true),
        person('s1', name: 'Omar', role: 'listener', stage: 'on_stage', seat: 1, mic: true, canPublish: true),
        person('s2', name: 'Sara', role: 'listener', stage: 'invited', seat: 2),
        person('l1', name: 'Yusuf', role: 'listener', hand: _hand),
        person('l2', name: 'Hana', role: 'listener'),
      ]);
    });

    testWidgets('shows the host, the seats (taken, invited, empty, locked) and the listeners', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      expect(find.text('Evening reading circle'), findsOneWidget);
      expect(find.bySemanticsLabel('Host, You, speaking'), findsOneWidget);
      expect(find.bySemanticsLabel('Seat 1, Omar'), findsOneWidget);
      expect(find.bySemanticsLabel('Seat 2, Sara, Invited'), findsOneWidget);
      expect(find.bySemanticsLabel('Seat 3, Empty'), findsOneWidget);
      expect(find.bySemanticsLabel('Seat 4, Locked'), findsOneWidget);
      expect(find.text('Listeners (2)'), findsOneWidget);
      expect(find.bySemanticsLabel('Yusuf, hand raised'), findsOneWidget);
      expect(find.bySemanticsLabel('Hana'), findsOneWidget);

      // Speaking and muted follow the room.
      kit.update('s1', (_) => person('s1', name: 'Omar', role: 'listener', stage: 'on_stage', seat: 1, speaking: true));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Seat 1, Omar, speaking, muted'), findsOneWidget);
    });

    testWidgets("a seat's menu: mute and move a speaker, lock a seat, bring someone up to it", (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 1, Omar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mute'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 1, Omar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to listeners'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 2, Sara, Invited'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel invitation'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 3, Empty'));
      await tester.pumpAndSettle();
      expect(find.text('Bring someone up'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Yusuf')));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 3, Empty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock seat'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Seat 4, Locked'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unlock seat'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      expect(calls, ['mute s1', 'send-back s1', 'send-back s2', 'bring l1 3', 'lock 3', 'unlock 4']);
    });

    testWidgets("the hand queue and a listener's menu", (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Raised hands (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bring up'));
      await pumpAsync(tester);
      await tester.tap(find.text('Invite to speak'));
      await pumpAsync(tester);
      await tester.tap(find.text('Dismiss'));
      await pumpAsync(tester);
      Navigator.of(tester.element(find.text('Raised hands'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Hana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Invite to speak'));
      await tester.pumpAndSettle();
      await pumpAsync(tester);

      expect(calls, ['bring l1 -', 'invite l1 -', 'lower l1', 'invite l2 -']);
    });

    testWidgets('the host mutes themselves and leaves quietly', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      await tester.tap(find.bySemanticsLabel('Mute'));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(false)).called(1);

      await tester.tap(find.bySemanticsLabel('Leave quietly'));
      await pumpAsync(tester);
      verify(() => kit.room.leave()).called(1);
      expect(left, 1);
      expect(kit.sent, isEmpty);
    });

    testWidgets('a locked seat change arrives as a data message', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      kit.data(stageTopic, {
        'type': 'stage',
        'seats': 4,
        'locked_seats': [3, 4],
        'sources': ['microphone'],
      });
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Seat 3, Locked'), findsOneWidget);
    });
  });

  group('listener', () {
    LiveParticipant me({String? stage, int? seat, String? hand, bool canPublish = false, bool mic = false}) => person(
      'me',
      name: 'Yusuf',
      role: 'listener',
      local: true,
      stage: stage,
      seat: seat,
      hand: hand,
      canPublish: canPublish,
      mic: mic,
    );

    setUp(() {
      kit = KitRoom([me(), person('host', name: 'Amina', role: 'host', mic: true, canPublish: true)]);
    });

    testWidgets('raises a hand, accepts the invitation, speaks with the microphone on, goes back', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Mute'), findsNothing);
      // No host menus for listeners.
      await tester.tap(find.bySemanticsLabel('Seat 1, Empty'));
      await tester.pumpAndSettle();
      expect(find.text('Lock seat'), findsNothing);

      api.answers['POST /api/v1/stage/hand'] = stageMember('me', hand: _hand);
      await tester.tap(find.bySemanticsLabel('Raise hand'));
      await pumpAsync(tester);
      expect(find.text('Your hand is raised. The host can invite you to speak.'), findsOneWidget);

      kit.update('me', (_) => me(stage: 'invited', seat: 2, hand: _hand));
      await pumpAsync(tester);
      expect(find.text('The host invited you to speak.'), findsOneWidget);
      api.answers['POST /api/v1/stage/invitation/accept'] = stageMember('me', status: 'on_stage', seat: 2);
      await tester.tap(find.text('Speak'));
      await pumpAsync(tester);

      kit.update('me', (_) => me(stage: 'on_stage', seat: 2, canPublish: true));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(true)).called(1);
      kit.update('me', (_) => me(stage: 'on_stage', seat: 2, canPublish: true, mic: true));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Seat 2, You'), findsOneWidget);
      expect(find.bySemanticsLabel('Mute'), findsOneWidget);

      api.answers['POST /api/v1/stage/leave'] = stageMember('me');
      await tester.tap(find.bySemanticsLabel('Back to listening'));
      await pumpAsync(tester);
      expect(api.requests.last, 'POST /api/v1/stage/leave');
    });

    testWidgets('shows that the room closed', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      kit.events.add(const Disconnected(LiveDisconnectReason.roomClosed));
      await pumpAsync(tester);
      expect(find.text('The room has closed.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      expect(left, 1);
    });

    testWidgets('Arabic, right to left: Arabic words, the host on the right', (tester) async {
      await tester.pumpWidget(kitApp(screen(texts: PiShiftAudioRoomTexts.arabic), direction: TextDirection.rtl));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('رفع اليد'), findsOneWidget);
      expect(find.bySemanticsLabel('المقعد 1, فارغ'), findsOneWidget);
      final width = tester.getSize(find.byType(PiShiftAudioRoomScreen)).width;
      expect(tester.getCenter(find.bySemanticsLabel('المضيف, Amina')).dx, greaterThan(width / 2));
    });

    testWidgets('texts follow the locale when none are given', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: anyLocaleDelegates,
          home: screen(),
        ),
      );
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('مغادرة بهدوء'), findsOneWidget);
    });
  });

  testWidgets('fits a small phone (320x568) with text scale 2 in Arabic', (tester) async {
    smallPhone(tester);
    api.answers['GET /api/v1/stage'] = _stage(seats: 8, locked: [7, 8]);
    for (final host in [true, false]) {
      kit = KitRoom([
        person(
          'me',
          name: 'يوسف عبد الرحمن الطويل',
          role: host ? 'host' : 'listener',
          local: true,
          mic: host,
          stage: host ? null : 'invited',
          seat: host ? null : 3,
        ),
        if (!host) person('host', name: 'أمينة', role: 'host', mic: true),
        for (var i = 1; i <= 2; i++)
          person('s$i', name: 'متحدث رقم $i', role: 'listener', stage: 'on_stage', seat: i, mic: i == 1),
        for (var i = 1; i <= 12; i++)
          person('l$i', name: 'مستمع رقم $i', role: 'listener', hand: i.isEven ? _hand : null),
      ]);
      await tester.pumpWidget(
        kitApp(
          screen(texts: PiShiftAudioRoomTexts.arabic),
          direction: TextDirection.rtl,
          size: const Size(320, 568),
          textScale: 2,
        ),
      );
      await pumpAsync(tester);
      expect(tester.takeException(), isNull, reason: host ? 'host' : 'listener');
      if (host) {
        await tester.tap(find.bySemanticsLabel('المقعد 4, فارغ'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.text('إصعاد شخص'))).pop();
        await tester.pumpAndSettle();
      }
    }
  });
}
