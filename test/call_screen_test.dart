import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';

class Harness {
  Harness({required bool video, required bool outgoing}) {
    room = fakeRoom(events, participants: participants, current: () => people, connection: connection);
    call = PiShiftCall(
      callId: 'call1',
      callUuid: 'uuid1',
      peerName: 'Amina Haddad',
      video: video,
      outgoing: outgoing,
      room: room,
      ui: ui,
      onHangUp: (_) async => hungUp++,
    );
  }

  final events = StreamController<LiveEvent>.broadcast();
  final participants = StreamController<List<LiveParticipant>>.broadcast();
  final connection = StreamController<LiveConnectionState>.broadcast();
  final ui = FakeUi();
  late final MockRoom room;
  late final PiShiftCall call;
  List<LiveParticipant> people = const [
    LiveParticipant(identity: 'me', name: 'Me', isLocal: true, microphoneEnabled: true),
    LiveParticipant(identity: 'user-17', name: 'Amina Haddad'),
  ];
  int hungUp = 0;
  int closed = 0;

  void say(Map<String, Object?> message) =>
      events.add(DataReceived(data: utf8.encode(jsonEncode(message)), topic: callTopic));

  Widget app({
    PiShiftCallTexts? texts,
    TextDirection direction = TextDirection.ltr,
    ThemeData? theme,
    PiShiftCallTheme? callTheme,
  }) => MaterialApp(
    theme: theme,
    home: Directionality(
      textDirection: direction,
      child: PiShiftCallScreen(call: call, texts: texts, theme: callTheme, onClose: () => closed++),
    ),
  );
}

/// Pumps, then lets real async run: the mocked room's futures complete outside the test's fake time.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  await tester.pump();
}

void main() {
  testWidgets('a placed call rings, connects, counts time and ends', (tester) async {
    final h = Harness(video: false, outgoing: true);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app());

    expect(find.text('Amina Haddad'), findsOneWidget);
    expect(find.text('Calling…'), findsOneWidget);
    expect(find.bySemanticsLabel('Cancel'), findsOneWidget);

    h.say({'event': 'accepted', 'state': 'accepted', 'identity': 'user-17'});
    await settle(tester);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.bySemanticsLabel('End call'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('0:03'), findsOneWidget);

    h.say({'event': 'ended', 'state': 'ended', 'identity': 'user-17', 'reason': 'ended_by_participant'});
    await settle(tester);
    await settle(tester);
    expect(find.text('Call ended · 0:03'), findsOneWidget);
    expect(h.closed, 0);

    await tester.pump(const Duration(seconds: 2));
    expect(h.closed, 1);
  });

  testWidgets('mute and speaker toggle and say so', (tester) async {
    final h = Harness(video: false, outgoing: false);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app());
    // A voice call starts on the earpiece.
    verify(() => h.room.setSpeakerOn(false)).called(1);
    expect(tester.getSemantics(find.bySemanticsLabel('Speaker')), isSemantics(isButton: true, isToggled: false));

    await tester.tap(find.bySemanticsLabel('Mute'));
    await settle(tester);
    verify(() => h.room.setMicrophone(false)).called(1);
    expect(find.bySemanticsLabel('Unmute'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Unmute')), isSemantics(isButton: true, isToggled: true));

    await tester.tap(find.bySemanticsLabel('Speaker'));
    await settle(tester);
    verify(() => h.room.setSpeakerOn(true)).called(1);
    expect(h.call.speakerOn, isTrue);

    await tester.tap(find.bySemanticsLabel('End call'));
    await settle(tester);
    await settle(tester);
    expect(h.hungUp, 1);
    expect(find.textContaining('Call ended'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a microphone that could not start says so; tapping or coming back retries it', (tester) async {
    final h = Harness(video: false, outgoing: false);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app());
    expect(find.text('Your microphone is off. Tap to turn it on.'), findsNothing);

    h.events.add(MediaFailed('microphone', Exception('permission not granted')));
    await settle(tester);
    expect(find.text('Your microphone is off. Tap to turn it on.'), findsOneWidget);
    // The mute control shows the microphone as off, and tapping it turns it on.
    expect(find.bySemanticsLabel('Unmute'), findsOneWidget);

    when(() => h.room.setMicrophone(true)).thenThrow(Exception('still no permission'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    verify(() => h.room.setMicrophone(true)).called(1);
    expect(find.text('Your microphone is off. Tap to turn it on.'), findsOneWidget);

    when(() => h.room.setMicrophone(true)).thenAnswer((_) async {});
    await tester.tap(find.text('Your microphone is off. Tap to turn it on.'));
    await settle(tester);
    expect(find.text('Your microphone is off. Tap to turn it on.'), findsNothing);
    expect(find.bySemanticsLabel('Mute'), findsOneWidget);
  });

  testWidgets('each way a call ends has its own words', (tester) async {
    for (final (state, reason, text) in [
      ('declined', null, 'Declined'),
      ('busy', null, 'Busy'),
      ('missed', 'no_answer', 'No answer'),
      ('failed', null, 'Call failed'),
    ]) {
      final h = Harness(video: false, outgoing: true);
      await h.call.join('wss://media.test', 'jwt');
      await tester.pumpWidget(h.app());

      h.say({'event': state, 'state': state, 'reason': reason});
      await settle(tester);
      await settle(tester);
      expect(find.text(text), findsOneWidget, reason: state);
      await tester.pump(const Duration(seconds: 2));
    }
  });

  testWidgets('a lost connection says so; reconnecting shows while it lasts', (tester) async {
    final h = Harness(video: false, outgoing: false);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app());

    h.connection.add(LiveConnectionState.reconnecting);
    await settle(tester);
    expect(find.text('Reconnecting…'), findsOneWidget);

    h.events.add(const Disconnected(LiveDisconnectReason.connectionLost));
    await settle(tester);
    await settle(tester);
    expect(find.textContaining('Connection lost'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('video: camera and switch controls, preview in the top end corner', (tester) async {
    final h = Harness(video: true, outgoing: false);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app());

    expect(find.text('Camera off'), findsOneWidget);
    final width = tester.getSize(find.byType(PiShiftCallScreen)).width;
    expect(tester.getCenter(find.text('Camera off')).dx, greaterThan(width / 2));

    await tester.tap(find.bySemanticsLabel('Turn camera on'));
    await settle(tester);
    verify(() => h.room.setCamera(true)).called(1);

    h.people = const [
      LiveParticipant(identity: 'me', name: 'Me', isLocal: true, microphoneEnabled: true, cameraEnabled: true),
      LiveParticipant(identity: 'user-17', name: 'Amina Haddad'),
    ];
    h.participants.add(h.people);
    await settle(tester);
    expect(find.bySemanticsLabel('Turn camera off'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Switch camera'));
    verify(() => h.room.switchCamera()).called(1);

    await tester.runAsync(h.call.hangUp);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Arabic, right to left: Arabic words and the preview moves to the left', (tester) async {
    final h = Harness(video: true, outgoing: false);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(h.app(texts: PiShiftCallTexts.arabic, direction: TextDirection.rtl));

    expect(find.bySemanticsLabel('كتم الصوت'), findsOneWidget);
    expect(find.bySemanticsLabel('إنهاء المكالمة'), findsOneWidget);
    final width = tester.getSize(find.byType(PiShiftCallScreen)).width;
    expect(tester.getCenter(find.text('الكاميرا متوقفة')).dx, lessThan(width / 2));
    // The name sits on the start (right) side.
    expect(tester.getTopRight(find.text('Amina Haddad')).dx, greaterThan(width / 2));

    h.say({'event': 'ended', 'state': 'ended'});
    await settle(tester);
    await settle(tester);
    expect(find.textContaining('انتهت المكالمة'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('texts follow the locale when none are given', (tester) async {
    final h = Harness(video: false, outgoing: true);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('ar'),
        delegates: const [DefaultWidgetsLocalizations.delegate, DefaultMaterialLocalizations.delegate],
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: PiShiftCallScreen(call: h.call),
          ),
        ),
      ),
    );

    expect(find.text('جارٍ الاتصال…'), findsOneWidget);
    await tester.runAsync(h.call.hangUp);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets("the app's theme extension sets the colours; a passed theme wins", (tester) async {
    final h = Harness(video: false, outgoing: true);
    await h.call.join('wss://media.test', 'jwt');
    await tester.pumpWidget(
      h.app(
        theme: ThemeData(
          extensions: const [PiShiftCallTheme(backgroundColor: Color(0xFF123456), endColor: Color(0xFF00AA00))],
        ),
        callTheme: const PiShiftCallTheme(endColor: Color(0xFFAA0000)),
      ),
    );

    final screen = tester.widget<Material>(
      find.descendant(of: find.byType(PiShiftCallScreen), matching: find.byType(Material)).first,
    );
    expect(screen.color, const Color(0xFF123456));
    final end = tester.widget<Material>(
      find.descendant(of: find.bySemanticsLabel('Cancel'), matching: find.byType(Material)),
    );
    expect(end.color, const Color(0xFFAA0000));

    await tester.runAsync(h.call.hangUp);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('fits a small phone (320 wide) with large text without overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final video in [false, true]) {
      final h = Harness(video: video, outgoing: false);
      await h.call.join('wss://media.test', 'jwt');
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.3)),
          child: h.app(texts: PiShiftCallTexts.arabic, direction: TextDirection.rtl),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.runAsync(h.call.hangUp);
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
    }
  });

  test('durations and end words', () {
    expect(PiShiftCallTexts.duration(const Duration(seconds: 5)), '0:05');
    expect(PiShiftCallTexts.duration(const Duration(minutes: 4, seconds: 5)), '4:05');
    expect(PiShiftCallTexts.duration(const Duration(hours: 1, minutes: 2, seconds: 9)), '1:02:09');
    const t = PiShiftCallTexts();
    expect(t.endedText(const CallEnd('ended', reason: 'connection_lost')), 'Connection lost');
    expect(t.endedText(const CallEnd('failed', reason: 'join_failed')), 'Call failed');
    expect(t.endedText(const CallEnd('cancelled')), 'Call cancelled');
    expect(t.copyWith(endCall: 'Hang up').endCall, 'Hang up');
    expect(PiShiftCallTexts.forLocale(const Locale('ar', 'SA')).endCall, 'إنهاء المكالمة');
    expect(PiShiftCallTexts.forLocale(const Locale('fr')).endCall, 'End call');
  });
}
