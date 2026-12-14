import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';
import 'support/kit_harness.dart';

const _all = ['camera', 'microphone', 'screen_share'];

void main() {
  group('pre-join', () {
    testWidgets('picks the name, microphone and camera, then joins', (tester) async {
      MeetingJoinChoices? chosen;
      await tester.pumpWidget(
        kitApp(
          PiShiftMeetingPreJoin(
            title: 'Tajweed, lesson 4',
            cameraPreview: () async => null,
            onJoin: (c) async => chosen = c,
          ),
        ),
      );
      await pumpAsync(tester);
      expect(find.text('Tajweed, lesson 4'), findsOneWidget);
      expect(find.text('Camera off'), findsOneWidget);

      // A name is needed first.
      await tester.tap(find.text('Join'));
      await pumpAsync(tester);
      expect(chosen, isNull);

      await tester.enterText(find.byType(TextField), '  Aicha ');
      await tester.tap(find.bySemanticsLabel('Mute'));
      await tester.tap(find.bySemanticsLabel('Turn camera off'));
      await tester.pump();
      expect(find.bySemanticsLabel('Unmute'), findsOneWidget);
      expect(find.bySemanticsLabel('Turn camera on'), findsOneWidget);

      await tester.tap(find.text('Join'));
      await pumpAsync(tester);
      expect(chosen?.name, 'Aicha');
      expect(chosen?.microphone, isFalse);
      expect(chosen?.camera, isFalse);
    });

    testWidgets('a join that fails says so and can be tried again', (tester) async {
      var tries = 0;
      await tester.pumpWidget(
        kitApp(
          PiShiftMeetingPreJoin(
            initialName: 'Aicha',
            cameraPreview: () async => throw Exception('no camera'),
            onJoin: (_) async {
              tries++;
              throw Exception('meeting_not_open');
            },
          ),
        ),
      );
      await pumpAsync(tester);
      await tester.tap(find.text('Join'));
      await pumpAsync(tester);
      expect(find.text('Could not join. Try again.'), findsOneWidget);
      await tester.tap(find.text('Join'));
      await pumpAsync(tester);
      expect(tries, 2);
    });

    testWidgets('fits a small phone with text scale 2 in Arabic', (tester) async {
      smallPhone(tester);
      await tester.pumpWidget(
        kitApp(
          PiShiftMeetingPreJoin(
            title: 'درس التجويد الرابع مع الأستاذ علي',
            texts: PiShiftMeetingTexts.arabic,
            cameraPreview: () async => null,
            onJoin: (_) async {},
          ),
          direction: TextDirection.rtl,
          size: const Size(320, 568),
          textScale: 2,
        ),
      );
      await pumpAsync(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('انضمام'), findsOneWidget);
    });
  });

  group('meeting', () {
    late KitRoom kit;
    final calls = <String>[];
    var left = 0;
    late StreamController<List<MeetingGuest>> waiting;

    setUp(() {
      calls.clear();
      left = 0;
      waiting = StreamController<List<MeetingGuest>>();
    });

    Widget screen({PiShiftMeetingTexts? texts, MeetingLayout layout = MeetingLayout.grid}) => PiShiftMeetingScreen(
      room: kit.room,
      title: 'Tajweed, lesson 4',
      waiting: waiting.stream,
      layout: layout,
      texts: texts,
      onLeave: () => left++,
      hostActions: PiShiftMeetingHostActions(
        onAdmit: (id) async => calls.add('admit $id'),
        onDeny: (id) async => calls.add('deny $id'),
        onMute: (id) async => calls.add('mute $id'),
        onRemove: (id) async => calls.add('remove $id'),
        onMuteAll: () async => calls.add('mute-all'),
        onEnd: () async => calls.add('end'),
      ),
    );

    LiveParticipant student({
      String role = 'participant',
      bool canPublish = true,
      bool mic = false,
      bool camera = false,
    }) => person(
      'me',
      name: 'Aicha',
      role: role,
      local: true,
      canPublish: canPublish,
      mic: mic,
      camera: camera,
      sources: const ['camera', 'microphone'],
    );

    testWidgets('waits in the lobby, is admitted without reconnecting, and media turns on', (tester) async {
      kit = KitRoom([student(role: 'waiting', canPublish: false)]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.text('Waiting to be let in'), findsOneWidget);
      expect(find.text('Tajweed, lesson 4'), findsOneWidget);

      kit.set([
        student(),
        person('teacher', name: 'Ustadh Ali', role: 'host', mic: true, camera: true, canPublish: true),
      ]);
      await pumpAsync(tester);
      expect(find.text('Waiting to be let in'), findsNothing);
      verify(() => kit.room.setMicrophone(true)).called(1);
      verify(() => kit.room.setCamera(true)).called(1);
      expect(find.bySemanticsLabel('Ustadh Ali (Host)'), findsOneWidget);
      expect(find.bySemanticsLabel('Aicha (You)'), findsOneWidget);
      // A participant may not share their screen in this meeting.
      expect(find.bySemanticsLabel('Share screen'), findsNothing);
    });

    testWidgets('turned away from the lobby says so', (tester) async {
      kit = KitRoom([student(role: 'waiting', canPublish: false)]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      kit.set(const []);
      kit.events.add(const Disconnected(LiveDisconnectReason.removed));
      await pumpAsync(tester);
      expect(find.text('The host did not let you in.'), findsOneWidget);
    });

    testWidgets('removed from the meeting says so', (tester) async {
      kit = KitRoom([student()]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      kit.set(const []);
      kit.events.add(const Disconnected(LiveDisconnectReason.removed));
      await pumpAsync(tester);
      expect(find.text('You were removed from the meeting.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      expect(left, 1);
    });

    testWidgets('muted by the host: a notice, tap to unmute; muting yourself shows none', (tester) async {
      kit = KitRoom([student(mic: true)]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);

      await tester.tap(find.bySemanticsLabel('Mute'));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(false)).called(1);
      kit.set([student()]);
      await pumpAsync(tester);
      expect(find.text('The host muted you. Tap to unmute.'), findsNothing);

      kit.set([student(mic: true)]);
      await pumpAsync(tester);
      await tester.pump(const Duration(seconds: 4));
      kit.set([student()]);
      await pumpAsync(tester);
      expect(find.text('The host muted you. Tap to unmute.'), findsOneWidget);

      await tester.tap(find.text('The host muted you. Tap to unmute.'));
      await pumpAsync(tester);
      verify(() => kit.room.setMicrophone(true)).called(1);
      expect(find.text('The host muted you. Tap to unmute.'), findsNothing);
    });

    testWidgets('a shared screen shows full, with everyone in a strip', (tester) async {
      kit = KitRoom([
        student(),
        person('teacher', name: 'Ustadh Ali', role: 'host', screen: true, canPublish: true),
        person('s2', name: 'Omar', role: 'participant'),
      ]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Ustadh Ali is sharing their screen'), findsOneWidget);
      expect(find.bySemanticsLabel('Omar'), findsOneWidget);
    });

    testWidgets('grid and speaker layouts', (tester) async {
      kit = KitRoom([
        student(),
        person('teacher', name: 'Ustadh Ali', role: 'host', canPublish: true),
        person('s2', name: 'Omar', role: 'participant'),
        person('s3', name: 'Sara', role: 'participant'),
      ]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      final gridTile = tester.getSize(find.bySemanticsLabel('Omar'));

      await tester.tap(find.byTooltip('Speaker view'));
      await pumpAsync(tester);
      kit.update('s3', (_) => person('s3', name: 'Sara', role: 'participant', speaking: true));
      await pumpAsync(tester);
      final featured = tester.getSize(find.bySemanticsLabel('Sara'));
      final small = tester.getSize(find.bySemanticsLabel('Omar'));
      expect(featured.height, greaterThan(gridTile.height));
      expect(small.height, lessThan(gridTile.height));

      await tester.tap(find.byTooltip('Grid view'));
      await pumpAsync(tester);
      expect(tester.getSize(find.bySemanticsLabel('Sara')), gridTile);
    });

    testWidgets('the host: lobby queue, admit, deny, mute, remove, mute everyone, end for all', (tester) async {
      kit = KitRoom([
        person('teacher', name: 'Ustadh Ali', role: 'host', local: true, mic: true, canPublish: true, sources: _all),
        person('s1', name: 'Omar', role: 'participant', mic: true),
        person('s2', name: 'Sara', role: 'participant'),
      ]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('Share screen'), findsOneWidget);

      waiting.add(const [MeetingGuest(identity: 'g1', name: 'Hana')]);
      await pumpAsync(tester);
      await tester.tap(find.byTooltip('Participants (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting in the lobby (1)'), findsOneWidget);
      expect(find.text('In the meeting (3)'), findsOneWidget);

      await tester.tap(find.text('Admit'));
      await pumpAsync(tester);
      await tester.tap(find.text('Deny'));
      await pumpAsync(tester);
      await tester.tap(find.text('Mute everyone'));
      await pumpAsync(tester);
      // Only Omar's microphone is on, so only he has a mute button.
      await tester.tap(find.text('Mute'));
      await pumpAsync(tester);
      await tester.ensureVisible(find.text('Remove').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').last);
      await pumpAsync(tester);

      // The panel follows the lobby.
      waiting.add(const []);
      await pumpAsync(tester);
      expect(find.text('Waiting in the lobby (1)'), findsNothing);
      expect(calls, ['admit g1', 'deny g1', 'mute-all', 'mute s1', 'remove s2']);

      Navigator.of(tester.element(find.text('In the meeting (3)'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Share screen'));
      await pumpAsync(tester);
      verify(() => kit.room.setScreenShare(true)).called(1);

      await tester.tap(find.bySemanticsLabel('Leave'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End for everyone'));
      await pumpAsync(tester);
      expect(calls.last, 'end');
      verify(() => kit.room.leave()).called(1);
      expect(left, 1);
    });

    testWidgets('a participant just leaves; no host controls in their panel', (tester) async {
      kit = KitRoom([student(), person('s1', name: 'Omar', role: 'participant', mic: true)]);
      await tester.pumpWidget(kitApp(screen()));
      await pumpAsync(tester);
      waiting.add(const [MeetingGuest(identity: 'g1', name: 'Hana')]);
      await pumpAsync(tester);
      await tester.tap(find.byTooltip('Participants'));
      await tester.pumpAndSettle();
      expect(find.text('Hana'), findsNothing);
      expect(find.text('Mute everyone'), findsNothing);
      expect(find.text('Remove'), findsNothing);
      Navigator.of(tester.element(find.text('In the meeting (2)'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Leave'));
      await pumpAsync(tester);
      verify(() => kit.room.leave()).called(1);
      expect(left, 1);
    });

    testWidgets('Arabic, right to left', (tester) async {
      kit = KitRoom([student(role: 'waiting', canPublish: false)]);
      await tester.pumpWidget(kitApp(screen(texts: PiShiftMeetingTexts.arabic), direction: TextDirection.rtl));
      await pumpAsync(tester);
      expect(find.text('في انتظار السماح بالدخول'), findsOneWidget);

      kit.set([student(), person('teacher', name: 'Ustadh Ali', role: 'host', canPublish: true)]);
      await pumpAsync(tester);
      expect(find.bySemanticsLabel('إلغاء الكتم'), findsOneWidget);
      final width = tester.getSize(find.byType(PiShiftMeetingScreen)).width;
      // The participants button sits at the end of the header: on the left.
      expect(tester.getCenter(find.byTooltip('المشاركون')).dx, lessThan(width / 2));
    });

    testWidgets('texts follow the locale when none are given', (tester) async {
      kit = KitRoom([student(role: 'waiting', canPublish: false)]);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: anyLocaleDelegates,
          home: screen(),
        ),
      );
      await pumpAsync(tester);
      expect(find.text('في انتظار السماح بالدخول'), findsOneWidget);
    });

    testWidgets(
      'fits a small phone (320x568) with text scale 2 in Arabic: lobby, grid, speaker, shared screen, panel',
      (tester) async {
        smallPhone(tester);
        Future<void> show(
          List<LiveParticipant> people, {
          MeetingLayout layout = MeetingLayout.grid,
          String? because,
        }) async {
          kit = KitRoom(people);
          await tester.pumpWidget(
            kitApp(
              screen(texts: PiShiftMeetingTexts.arabic, layout: layout),
              direction: TextDirection.rtl,
              size: const Size(320, 568),
              textScale: 2,
            ),
          );
          await pumpAsync(tester);
          expect(tester.takeException(), isNull, reason: because);
        }

        final crowd = [
          person(
            'teacher',
            name: 'الأستاذ علي بن محمد',
            role: 'host',
            local: true,
            mic: true,
            canPublish: true,
            sources: _all,
          ),
          for (var i = 1; i <= 7; i++)
            person('s$i', name: 'طالب رقم $i مع اسم طويل', role: 'participant', mic: i.isOdd),
        ];
        await show([student(role: 'waiting', canPublish: false)], because: 'lobby');
        await show(crowd, because: 'grid');
        await show(crowd, layout: MeetingLayout.speaker, because: 'speaker');
        await show([
          ...crowd.take(3),
          person('sh', name: 'مشارك الشاشة', role: 'participant', screen: true),
        ], because: 'screen');

        waiting.add([for (var i = 1; i <= 3; i++) MeetingGuest(identity: 'g$i', name: 'ضيف ينتظر رقم $i')]);
        await pumpAsync(tester);
        await tester.tap(find.byTooltip('المشاركون (3)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'panel');
      },
    );
  });
}
