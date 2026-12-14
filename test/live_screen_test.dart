import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';
import 'support/kit_harness.dart';

const _hand = '2026-12-20T10:00:00.000Z';

void main() {
  group('host', () {
    late KitRoom kit;
    late FakeStageApi api;
    final calls = <String>[];
    var left = 0;

    Widget screen({PiShiftLiveTexts? texts, PiShiftKitTheme? theme}) => PiShiftLiveScreen(
      room: kit.room,
      stage: api.stageFor(kit),
      title: 'Friday Q&A',
      texts: texts,
      theme: theme,
      onLeave: () => left++,
      hostActions: PiShiftLiveHostActions(
        onBringUp: (id) async => calls.add('bring $id'),
        onInvite: (id) async => calls.add('invite $id'),
        onSendBack: (id) async => calls.add('send-back $id'),
        onLowerHand: (id) async => calls.add('lower $id'),
        onEnd: () async => calls.add('end'),
      ),
    );

    setUp(() {
      calls.clear();
      left = 0;
      api = FakeStageApi();
      kit = KitRoom([
        person('host', name: 'Amina', role: 'host', local: true, mic: true, camera: true, canPublish: true),
        person('v1', name: 'Omar', role: 'viewer'),
        person('v2', name: 'Sara', role: 'viewer', hand: _hand),
      ]);
    });

    testWidgets('sees the viewer count, controls their camera and microphone', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('2 watching'), findsOneWidget);
      expect(find.text('Friday Q&A'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Mute'));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(false)).called(1);

      await tester.tap(find.bySemanticsLabel('Turn camera off'));
      await pumpAsync(tester);
      verify(() => kit.room.setCamera(false)).called(1);

      await tester.tap(find.bySemanticsLabel('Flip camera'));
      await pumpAsync(tester);
      verify(() => kit.room.switchCamera()).called(1);

      kit.set([...kit.people, person('v3', role: 'viewer')]);
      await pumpAsync(tester);
      expect(find.text('3 watching'), findsOneWidget);
    });

    testWidgets('handles requests to join: bring on, invite, dismiss, send back', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Requests to join (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Sara'), findsOneWidget);

      await tester.tap(find.text('Bring on'));
      await pumpAsync(tester);
      await tester.tap(find.text('Invite'));
      await pumpAsync(tester);
      await tester.tap(find.text('Dismiss'));
      await pumpAsync(tester);
      expect(calls, ['bring v2', 'invite v2', 'lower v2']);

      // Sara comes on: the sheet follows, and she can be sent back.
      kit.update(
        'v2',
        (p) => person('v2', name: 'Sara', role: 'viewer', stage: 'on_stage', canPublish: true, camera: true),
      );
      await pumpAsync(tester);
      expect(find.text('No requests yet.'), findsOneWidget);
      await tester.tap(find.text('Remove from live'));
      await pumpAsync(tester);
      expect(calls.last, 'send-back v2');

      // Behind the sheet, Sara shows as a co-host.
      Navigator.of(tester.element(find.text('No requests yet.'))).pop();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Sara'), findsOneWidget);
    });

    testWidgets('ends the live after asking, then leaves', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('End live'));
      await tester.pumpAndSettle();
      expect(find.text('End the live for everyone?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      await tester.tap(find.bySemanticsLabel('End live'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'End live'));
      await pumpAsync(tester);
      expect(calls, ['end']);
      verify(() => kit.room.leave()).called(1);
      expect(left, 1);
    });

    testWidgets('a failed host action says so', (tester) async {
      await tester.pumpWidget(
        kitApp(
          PiShiftLiveScreen(
            room: kit.room,
            hostActions: PiShiftLiveHostActions(onBringUp: (_) async => throw Exception('backend down')),
          ),
        ),
      );
      await pumpAsync(tester);
      await tester.tap(find.bySemanticsLabel('Requests to join (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bring on'));
      await pumpAsync(tester);
      Navigator.of(tester.element(find.text('Bring on'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('That did not work. Try again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('That did not work. Try again.'), findsNothing);
    });

    testWidgets("the app's theme extension sets the colours; a passed theme wins", (tester) async {
      await tester.pumpWidget(
        kitApp(
          screen(theme: const PiShiftKitTheme(dangerColor: Color(0xFFAA0000))),
          theme: ThemeData(
            extensions: const [PiShiftKitTheme(backgroundColor: Color(0xFF123456), dangerColor: Color(0xFF00AA00))],
          ),
        ),
      );
      await pumpAsync(tester);
      final background = tester.widget<Material>(
        find.descendant(of: find.byType(PiShiftLiveScreen), matching: find.byType(Material)).first,
      );
      expect(background.color, const Color(0xFF123456));
      final end = tester.widget<Material>(
        find.descendant(of: find.bySemanticsLabel('End live'), matching: find.byType(Material)),
      );
      expect(end.color, const Color(0xFFAA0000));
    });
  });

  group('viewer', () {
    late KitRoom kit;
    late FakeStageApi api;
    var left = 0;

    LiveParticipant me({String? stage, String? hand, bool canPublish = false, bool canPublishData = true}) => person(
      'me',
      name: 'Yusuf',
      role: 'viewer',
      local: true,
      stage: stage,
      hand: hand,
      canPublish: canPublish,
      canPublishData: canPublishData,
    );

    setUp(() {
      left = 0;
      api = FakeStageApi();
      kit = KitRoom([
        me(),
        person('host', name: 'Amina', role: 'host', mic: true, camera: true, canPublish: true),
        person('v2', name: 'Sara', role: 'viewer'),
      ]);
    });

    Widget screen({LiveChatModerator? onMessage, PiShiftLiveTexts? texts}) => PiShiftLiveScreen(
      room: kit.room,
      stage: api.stageFor(kit),
      onMessage: onMessage,
      texts: texts,
      onLeave: () => left++,
    );

    testWidgets('asks to join, is invited, accepts and goes live with camera and microphone', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.text('2 watching'), findsOneWidget);
      expect(find.text('Waiting for the host to go live…'), findsNothing);

      api.answers['POST /api/v1/stage/hand'] = stageMember('me', hand: _hand);
      await tester.tap(find.bySemanticsLabel('Ask to join'));
      await pumpAsync(tester);
      expect(api.requests, contains('POST /api/v1/stage/hand'));
      expect(find.text('Your hand is raised. The host can invite you on.'), findsOneWidget);
      expect(find.bySemanticsLabel('Lower hand'), findsOneWidget);

      kit.update('me', (_) => me(stage: 'invited', hand: _hand));
      await pumpAsync(tester);
      expect(find.text('The host invited you to join the live.'), findsOneWidget);

      api.answers['POST /api/v1/stage/invitation/accept'] = stageMember('me', status: 'on_stage');
      await tester.tap(find.text('Join'));
      await pumpAsync(tester);
      expect(api.requests, contains('POST /api/v1/stage/invitation/accept'));

      // Brought on: publishing is allowed, so the camera and microphone turn on.
      kit.update('me', (_) => me(stage: 'on_stage', canPublish: true));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(true)).called(1);
      verify(() => kit.room.setCamera(true)).called(1);
      expect(find.bySemanticsLabel('You'), findsOneWidget);

      api.answers['POST /api/v1/stage/leave'] = stageMember('me');
      await tester.tap(find.bySemanticsLabel('Leave the stage'));
      await pumpAsync(tester);
      expect(api.requests.last, 'POST /api/v1/stage/leave');
    });

    testWidgets('declines an invitation', (tester) async {
      kit.people = [me(stage: 'invited'), ...kit.people.skip(1)];
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      api.answers['POST /api/v1/stage/invitation/refuse'] = stageMember('me');
      await tester.tap(find.text('Not now'));
      await pumpAsync(tester);
      expect(api.requests.last, 'POST /api/v1/stage/invitation/refuse');
      expect(find.text('The host invited you to join the live.'), findsNothing);
    });

    testWidgets('sees a co-host the host brought on next to the host', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Sara'), findsNothing);

      kit.update(
        'v2',
        (_) => person('v2', name: 'Sara', role: 'viewer', stage: 'on_stage', camera: true, canPublish: true),
      );
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Sara'), findsOneWidget);
    });

    testWidgets('chats; the moderation hook hides and changes messages', (tester) async {
      await tester.pumpWidget(
        kitApp(
          screen(onMessage: (m) => m.text.contains('http') ? null : m.copyWith(text: m.text.replaceAll('bad', '***'))),
        ),
      );
      await pumpAsync(tester);

      await tester.enterText(find.byType(TextField), 'Salam everyone');
      await tester.tap(find.byTooltip('Send'));
      await pumpAsync(tester);
      expect(kit.sent.single.$1, chatTopic);
      expect(find.textContaining('Salam everyone'), findsOneWidget);

      kit.data(chatTopic, {'type': 'chat', 'id': 'a', 'text': 'bad joke'}, from: 'v2');
      kit.data(chatTopic, {'type': 'chat', 'id': 'b', 'text': 'visit http://spam'}, from: 'v2');
      await pumpAsync(tester);
      expect(find.textContaining('*** joke'), findsOneWidget);
      expect(find.textContaining('spam'), findsNothing);
    });

    testWidgets('without data permission there is no chat field', (tester) async {
      kit.people = [me(canPublishData: false), ...kit.people.skip(1)];
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('waits for the host, then shows how the live ended', (tester) async {
      kit.people = [me()];
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.text('Waiting for the host to go live…'), findsOneWidget);

      kit.events.add(const Disconnected(LiveDisconnectReason.roomClosed));
      await pumpAsync(tester);
      expect(find.text('The live has ended.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      expect(left, 1);
    });

    testWidgets('leaves with the close button', (tester) async {
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      await tester.tap(find.byTooltip('Leave'));
      await pumpAsync(tester);
      verify(() => kit.room.leave()).called(1);
      expect(left, 1);
    });

    testWidgets('Arabic, right to left: Arabic words, the close button on the left', (tester) async {
      await tester.pumpWidget(kitApp(screen(texts: PiShiftLiveTexts.arabic), direction: TextDirection.rtl));
      await pumpAsync(tester);
      expect(find.text('مباشر'), findsOneWidget);
      expect(find.text('2 يشاهدون'), findsOneWidget);
      expect(find.bySemanticsLabel('طلب الانضمام'), findsOneWidget);
      final width = tester.getSize(find.byType(PiShiftLiveScreen)).width;
      expect(tester.getCenter(find.byTooltip('مغادرة')).dx, lessThan(width / 2));
      expect(tester.getCenter(find.text('مباشر')).dx, greaterThan(width / 2));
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
      expect(find.text('مباشر'), findsOneWidget);
    });
  });

  testWidgets('fits a small phone (320x568) with text scale 2 in Arabic, host and viewer', (tester) async {
    smallPhone(tester);
    for (final host in [true, false]) {
      final kit = KitRoom([
        person(
          'me',
          name: 'يوسف عبد الرحمن',
          role: host ? 'host' : 'viewer',
          local: true,
          stage: host ? null : 'invited',
          canPublish: host,
          mic: host,
        ),
        if (!host) person('host', name: 'أمينة', role: 'host', canPublish: true),
        person('v2', name: 'سارة', role: 'viewer', stage: 'on_stage', canPublish: true, hand: null),
        person('v3', name: 'عمر', role: 'viewer', hand: _hand),
      ]);
      final api = FakeStageApi();
      await tester.pumpWidget(
        kitApp(
          PiShiftLiveScreen(
            room: kit.room,
            stage: api.stageFor(kit),
            title: 'سؤال وجواب يوم الجمعة مع الضيوف',
            texts: PiShiftLiveTexts.arabic,
          ),
          direction: TextDirection.rtl,
          size: const Size(320, 568),
          textScale: 2,
        ),
      );
      await pumpAsync(tester);
      for (var i = 0; i < 8; i++) {
        kit.data(chatTopic, {'type': 'chat', 'id': 'm$i', 'text': 'رسالة طويلة جدًا رقم $i في الدردشة'}, from: 'v3');
      }
      await pumpAsync(tester);
      expect(tester.takeException(), isNull, reason: host ? 'host' : 'viewer');

      if (host) {
        await tester.tap(find.bySemanticsLabel('طلبات الانضمام (1)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.text('طلبات الانضمام'))).pop();
        await tester.pumpAndSettle();
      }
    }
  });
}
