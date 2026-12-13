import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

import 'support/fakes.dart';

const _callId = '01kc4m8yq5r2t7v9w3x6z8a1b0';
const _uuid = '01a26d5a-7df3-1368-223f-1e2bdb9faaff';

Map<String, String> pushData({String event = 'ringing', DateTime? expires, String answeredBy = ''}) => {
  'type': 'pishift.call',
  'event': event,
  'call_id': _callId,
  'call_uuid': _uuid,
  'seq': event == 'ringing' ? '1' : '2',
  'caller': 'user-17',
  'caller_name': 'Amina',
  'video': '1',
  'answered_by': answeredBy,
  'ring_expires_at': (expires ?? DateTime.now().add(const Duration(seconds: 40))).toUtc().toIso8601String(),
};

void main() {
  group('CallPush.parse', () {
    test('reads an FCM data message', () {
      final push = CallPush.parse(pushData())!;

      expect(push.isRinging, isTrue);
      expect(push.callId, _callId);
      expect(push.callUuid, _uuid);
      expect(push.callerName, 'Amina');
      expect(push.video, isTrue);
      expect(push.answeredBy, isNull);
      expect(push.ringsFor(), greaterThan(const Duration(seconds: 30)));
    });

    test('reads the APNs payload, with pishift as a map or a JSON string', () {
      expect(CallPush.parse({'pishift': pushData()})?.callUuid, _uuid);
      expect(
        CallPush.parse({
          'aps': {'content-available': 1},
          'pishift': jsonEncode(pushData(event: 'cancelled')),
        })?.stopsRinging,
        isTrue,
      );
    });

    test('ignores other messages and broken pushes', () {
      expect(CallPush.parse({'type': 'chat', 'text': 'hi'}), isNull);
      expect(CallPush.parse({...pushData()}..remove('call_uuid')), isNull);
      expect(CallPush.parse({'pishift': '{not json'}), isNull);
    });

    test('round-trips through toData', () {
      final push = CallPush.parse(pushData(event: 'accepted', answeredBy: 'user-42'))!;
      final again = CallPush.parse(push.toData())!;

      expect(again.answeredBy, 'user-42');
      expect(again.ringExpiresAt, push.ringExpiresAt);
    });
  });

  group('handlePush', () {
    test('rings for a ringing push', () async {
      final ui = FakeUi();

      expect(await PiShiftCalls.handlePush(pushData(), ui: ui), isTrue);
      expect(ui.shown.single.callUuid, _uuid);
    });

    test('does not ring twice for the same call, nor for a ring that is already over', () async {
      final ui = FakeUi();
      await PiShiftCalls.handlePush(pushData(), ui: ui);
      await PiShiftCalls.handlePush(pushData(), ui: ui);
      await PiShiftCalls.handlePush(
        {...pushData(expires: DateTime.now().subtract(const Duration(seconds: 1)))}..['call_uuid'] = 'other',
        ui: ui,
      );

      expect(ui.shown, hasLength(1));
    });

    test('accepted elsewhere, cancelled or missed stops the ringing', () async {
      for (final event in ['accepted', 'cancelled', 'missed']) {
        final ui = FakeUi();
        await PiShiftCalls.handlePush(pushData(), ui: ui);
        await PiShiftCalls.handlePush(pushData(event: event), ui: ui);

        expect(ui.ended, [_uuid], reason: event);
      }
    });

    test('a call answered on this device keeps going when the accepted push arrives', () async {
      final ui = FakeUi()..active = [NativeCall(callUuid: _uuid, accepted: true, push: CallPush.parse(pushData()))];

      await PiShiftCalls.handlePush(
        pushData(event: 'accepted', answeredBy: 'user-42'),
        ui: ui,
      );

      expect(ui.ended, isEmpty);
    });

    test('returns false for other messages', () async {
      expect(await PiShiftCalls.handlePush({'type': 'chat'}, ui: FakeUi()), isFalse);
    });
  });

  group('answering', () {
    late FakeUi ui;
    late StreamController<LiveEvent> roomEvents;
    late MockRoom room;

    setUp(() {
      ui = FakeUi();
      roomEvents = StreamController<LiveEvent>.broadcast();
      room = fakeRoom(roomEvents);
    });

    test('accept asks the backend, joins the call room and marks the native call connected', () async {
      final answered = <String>[];
      final calls = PiShiftCalls(
        answer: (push) async {
          answered.add(push.callId);
          return const CallJoin(url: 'wss://media.test', token: 'jwt');
        },
        decline: (_) async {},
        ui: ui,
        roomFactory: () => room,
      );
      final handed = calls.calls.first;
      await calls.start();
      await PiShiftCalls.handlePush(pushData(), ui: ui);

      ui.actionsController.add(NativeCallAccepted(_uuid, ui.shown.single));
      final call = await handed;
      await settle();

      expect(answered, [_callId]);
      verify(() => room.join('wss://media.test', 'jwt', microphone: true, camera: true)).called(1);
      expect(ui.connected, [_uuid]);
      expect(call.status, CallStatus.connected);
      expect(call.peerName, 'Amina');
      expect(calls.current, same(call));
    });

    test('a call answered while the app was closed is picked up at start', () async {
      ui.active = [NativeCall(callUuid: _uuid, accepted: true, push: CallPush.parse(pushData()))];
      final calls = PiShiftCalls(
        answer: (_) async => const CallJoin(url: 'wss://media.test', token: 'jwt'),
        decline: (_) async {},
        ui: ui,
        roomFactory: () => room,
      );

      await calls.start();

      expect(calls.current?.callId, _callId);
      verify(() => room.join(any(), any(), microphone: true, camera: true)).called(1);
    });

    test('a failure answering at start is reported, not thrown', () async {
      ui.active = [NativeCall(callUuid: _uuid, accepted: true, push: CallPush.parse(pushData()))];
      final calls = PiShiftCalls(answer: (_) async => throw StateError('offline'), decline: (_) async {}, ui: ui);
      final error = calls.errors.first;

      await calls.start();

      expect(await error, isA<StateError>());
      expect(ui.ended, [_uuid]);
    });

    test('the backend refusing ends the native call and reports the error', () async {
      final calls = PiShiftCalls(
        answer: (_) async => throw StateError('already answered'),
        decline: (_) async {},
        ui: ui,
        roomFactory: () => room,
      );
      final error = calls.errors.first;
      await calls.start();

      ui.actionsController.add(NativeCallAccepted(_uuid, CallPush.parse(pushData())));

      expect(await error, isA<StateError>());
      expect(ui.ended, [_uuid]);
      verifyNever(
        () => room.join(
          any(),
          any(),
          microphone: any(named: 'microphone'),
          camera: any(named: 'camera'),
        ),
      );
    });

    test('decline tells the backend once', () async {
      final declined = <String>[];
      final calls = PiShiftCalls(answer: (_) async => null, decline: (push) async => declined.add(push.callId), ui: ui);
      await calls.start();

      ui.actionsController
        ..add(NativeCallDeclined(_uuid, CallPush.parse(pushData())))
        ..add(NativeCallDeclined(_uuid, CallPush.parse(pushData())));
      await settle();

      expect(declined, [_callId]);
    });

    test('a ring stopped by a push is not sent to the backend as a decline', () async {
      final declined = <String>[];
      final calls = PiShiftCalls(answer: (_) async => null, decline: (push) async => declined.add(push.callId), ui: ui);
      await calls.start();

      await PiShiftCalls.handlePush(pushData(), ui: ui);
      await PiShiftCalls.handlePush(pushData(event: 'cancelled'), ui: ui);
      await settle();

      expect(ui.ended, [_uuid]);
      expect(declined, isEmpty);
    });

    test('a new VoIP token is handed on', () async {
      final calls = PiShiftCalls(answer: (_) async => null, decline: (_) async {}, ui: ui);
      final token = calls.voipTokenChanges.first;
      await calls.start();

      ui.actionsController.add(const VoipTokenUpdated());

      expect(await token, 'voip-token');
      expect(await calls.voipToken(), 'voip-token');
    });
  });

  group('a call in progress', () {
    late FakeUi ui;
    late StreamController<LiveEvent> roomEvents;
    late MockRoom room;
    late PiShiftCalls calls;
    final hungUp = <String>[];

    Future<PiShiftCall> answeredCall() async {
      final handed = calls.calls.first;
      ui.actionsController.add(NativeCallAccepted(_uuid, CallPush.parse(pushData())));
      final call = await handed;
      await settle();
      return call;
    }

    setUp(() async {
      hungUp.clear();
      ui = FakeUi();
      roomEvents = StreamController<LiveEvent>.broadcast();
      room = fakeRoom(roomEvents);
      calls = PiShiftCalls(
        answer: (_) async => const CallJoin(url: 'wss://media.test', token: 'jwt'),
        decline: (_) async {},
        hangUp: (call) async => hungUp.add(call.callId),
        ui: ui,
        roomFactory: () => room,
      );
      await calls.start();
    });

    test('the other side hanging up leaves the room and closes the native call', () async {
      final call = await answeredCall();

      roomEvents.add(
        callMessage({'event': 'ended', 'state': 'ended', 'identity': 'user-17', 'reason': 'ended_by_participant'}),
      );
      final end = await call.ended;

      expect(end.state, 'ended');
      expect(end.reason, 'ended_by_participant');
      expect(end.byMe, isFalse);
      verify(() => room.leave()).called(1);
      expect(ui.ended, [_uuid]);
      expect(hungUp, isEmpty);
      expect(calls.current, isNull);
    });

    test('hanging up on this device tells the backend and closes the native call', () async {
      final call = await answeredCall();

      await call.hangUp();

      expect((await call.ended).byMe, isTrue);
      expect(hungUp, [_callId]);
      expect(ui.ended, [_uuid]);
    });

    test('hanging up from the system call UI does the same', () async {
      final call = await answeredCall();

      ui.actionsController.add(const NativeCallEnded(_uuid));
      await call.ended;
      await settle();

      expect(hungUp, [_callId]);
    });

    test('losing the connection ends the call', () async {
      final call = await answeredCall();

      roomEvents.add(const Disconnected(LiveDisconnectReason.connectionLost));

      expect((await call.ended).reason, 'connection_lost');
    });

    test('muting from the system UI or the app reaches the microphone', () async {
      final call = await answeredCall();

      ui.actionsController.add(const NativeCallMuteToggled(_uuid, true));
      await settle();
      verify(() => room.setMicrophone(false)).called(1);

      await call.setMuted(false);
      verify(() => room.setMicrophone(true)).called(1);
      expect(ui.mutes.last, (_uuid, false));

      await call.setSpeakerOn(true);
      // Once when the video call joined (loudspeaker by default), once here.
      verify(() => room.setSpeakerOn(true)).called(2);
    });

    test('other data messages and topics are ignored', () async {
      final call = await answeredCall();

      roomEvents
        ..add(DataReceived(data: utf8.encode('hello'), topic: 'chat'))
        ..add(DataReceived(data: utf8.encode('{broken'), topic: callTopic))
        ..add(callMessage({'event': 'joined', 'state': 'accepted'}));
      await settle();

      expect(call.isOver, isFalse);
    });
  });

  test('uuidFor turns a call id into the same UUID the server sends', () {
    expect(PiShiftCalls.uuidFor('01m9pnmzfk2dm24fry5fdszaqz'), '01a26d5a-7df3-1368-223f-1e2bdb9faaff');
    expect(PiShiftCalls.uuidFor('01M9PNMZFK2DM24FRY5FDSZAQZ'), '01a26d5a-7df3-1368-223f-1e2bdb9faaff');
    expect(() => PiShiftCalls.uuidFor('short'), throwsFormatException);
    expect(() => PiShiftCalls.uuidFor('01m9pnmzfk2dm24fry5fdszaqu'), throwsFormatException);
  });

  group('placing a call', () {
    test('rings as an outgoing system call, connects on accept, ends on decline', () async {
      final ui = FakeUi();
      final roomEvents = StreamController<LiveEvent>.broadcast();
      final room = fakeRoom(roomEvents);
      final calls = PiShiftCalls(answer: (_) async => null, decline: (_) async {}, ui: ui, roomFactory: () => room);

      final call = await calls.place(
        callId: _callId,
        callUuid: _uuid,
        calleeName: 'Yacine',
        join: const CallJoin(url: 'wss://media.test', token: 'jwt'),
      );

      expect(ui.outgoing, [_uuid]);
      expect(call.status, CallStatus.ringing);
      verify(() => room.join('wss://media.test', 'jwt', microphone: true, camera: false)).called(1);

      roomEvents.add(callMessage({'event': 'accepted', 'state': 'accepted', 'identity': 'user-42'}));
      await settle();
      expect(call.status, CallStatus.connected);
      expect(ui.connected, [_uuid]);

      roomEvents.add(callMessage({'event': 'ended', 'state': 'ended', 'identity': 'user-42'}));
      expect((await call.ended).state, 'ended');
    });

    test('the system echoing an accept for the connected outgoing call keeps it going', () async {
      final ui = FakeUi();
      final roomEvents = StreamController<LiveEvent>.broadcast();
      var answered = 0;
      final calls = PiShiftCalls(
        answer: (_) async {
          answered++;
          return null;
        },
        decline: (_) async {},
        ui: ui,
        roomFactory: () => fakeRoom(roomEvents),
      );
      await calls.start();

      final call = await calls.place(
        callId: _callId,
        callUuid: _uuid,
        calleeName: 'Yacine',
        join: const CallJoin(url: 'u', token: 't'),
      );
      roomEvents.add(callMessage({'event': 'accepted', 'state': 'accepted', 'identity': 'user-42'}));
      await settle();

      // iOS: setCallConnected on an outgoing call answers it in CallKit, which
      // the plugin reports as an accept with no push.
      ui.actionsController.add(const NativeCallAccepted(_uuid, null));
      await settle();

      expect(call.status, CallStatus.connected);
      expect(call.isOver, isFalse);
      expect(ui.ended, isEmpty);
      expect(answered, 0);
    });

    test('a callee declining ends a call that never connected', () async {
      final ui = FakeUi();
      final roomEvents = StreamController<LiveEvent>.broadcast();
      final calls = PiShiftCalls(
        answer: (_) async => null,
        decline: (_) async {},
        ui: ui,
        roomFactory: () => fakeRoom(roomEvents),
      );

      final call = await calls.place(
        callId: _callId,
        callUuid: _uuid,
        calleeName: 'Yacine',
        join: const CallJoin(url: 'u', token: 't'),
      );
      roomEvents.add(callMessage({'event': 'declined', 'state': 'declined', 'identity': 'user-42'}));

      expect((await call.ended).state, 'declined');
      expect(ui.ended, [_uuid]);
    });
  });

  group('a call on this device', () {
    late FakeUi ui;
    late StreamController<LiveEvent> roomEvents;
    late MockRoom room;

    PiShiftCall newCall({Future<void> Function(PiShiftCall)? onHangUp}) => PiShiftCall(
      callId: _callId,
      callUuid: _uuid,
      peerName: 'Amina',
      video: false,
      outgoing: false,
      room: room,
      ui: ui,
      onHangUp: onHangUp,
    );

    setUp(() {
      ui = FakeUi();
      roomEvents = StreamController<LiveEvent>.broadcast();
      room = fakeRoom(roomEvents);
    });

    test('hanging up tells the backend before leaving, so the server knows who ended it', () async {
      final told = <String>[];
      int? toldWhenLeaving;
      when(() => room.leave()).thenAnswer((_) async => toldWhenLeaving = told.length);
      final call = newCall(onHangUp: (c) async => told.add(c.callId));
      await call.join('u', 't');

      await call.hangUp();

      expect(toldWhenLeaving, 1);
      expect((await call.ended).byMe, isTrue);
    });

    test('a backend failing on hang up still leaves the room, then reports the error', () async {
      final call = newCall(onHangUp: (_) async => throw StateError('backend down'));
      await call.join('u', 't');

      await expectLater(call.hangUp(), throwsStateError);

      verify(() => room.leave()).called(1);
      expect(call.isOver, isTrue);
      expect(ui.ended, [_uuid]);
    });

    test('a microphone that cannot start is reported, and retrying fixes it', () async {
      final call = newCall();
      final changes = <bool>[];
      call.microphoneFailedChanges.listen(changes.add);
      await call.join('u', 't');

      roomEvents.add(MediaFailed('microphone', Exception('permission not granted')));
      await settle();
      expect(call.microphoneFailed, isTrue);

      when(() => room.setMicrophone(true)).thenThrow(Exception('still no permission'));
      expect(await call.retryMicrophone(), isFalse);
      expect(call.microphoneFailed, isTrue);

      when(() => room.setMicrophone(true)).thenAnswer((_) async {});
      expect(await call.retryMicrophone(), isTrue);
      expect(call.microphoneFailed, isFalse);
      expect(call.muted, isFalse);
      expect(ui.mutes.last, (_uuid, false));
      expect(changes, [true, false]);
    });

    test('a camera failure is not a microphone failure', () async {
      final call = newCall();
      await call.join('u', 't');

      roomEvents.add(MediaFailed('camera', Exception('no camera')));
      await settle();

      expect(call.microphoneFailed, isFalse);
    });

    test('unmuting from the system call UI retries the microphone too', () async {
      final call = newCall();
      await call.join('u', 't');
      roomEvents.add(MediaFailed('microphone', Exception('permission not granted')));
      await settle();

      await call.systemMuted(false);

      verify(() => room.setMicrophone(true)).called(1);
      expect(call.microphoneFailed, isFalse);
    });
  });

  test('requestPermissions asks for the microphone, and the camera only for video', () async {
    final asked = <bool>[];
    final original = PiShiftCalls.mediaProbe;
    PiShiftCalls.mediaProbe = (camera) async {
      asked.add(camera);
      return !camera;
    };
    addTearDown(() => PiShiftCalls.mediaProbe = original);

    expect(await PiShiftCalls.requestPermissions(), isTrue);
    expect(await PiShiftCalls.requestPermissions(camera: true), isFalse);
    expect(asked, [false, true]);
  });
}
