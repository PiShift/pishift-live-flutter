import 'dart:async';
import 'dart:convert';

import 'package:mocktail/mocktail.dart';
import 'package:pishift_live/pishift_live.dart';

class FakeUi implements NativeCallUi {
  final actionsController = StreamController<NativeCallAction>.broadcast();
  final shown = <CallPush>[];
  final ended = <String>[];
  final connected = <String>[];
  final outgoing = <String>[];
  final mutes = <(String, bool)>[];
  List<NativeCall> active = [];
  String? token = 'voip-token';

  @override
  Stream<NativeCallAction> get actions => actionsController.stream;

  @override
  Future<void> showIncoming(CallPush push, IncomingCallStyle style) async {
    shown.add(push);
    active = [...active, NativeCall(callUuid: push.callUuid, accepted: false, push: push)];
  }

  @override
  Future<void> startOutgoing({required String callUuid, required String calleeName, required bool video}) async =>
      outgoing.add(callUuid);

  @override
  Future<void> setConnected(String callUuid) async => connected.add(callUuid);

  @override
  Future<void> end(String callUuid) async {
    // Like the plugin: ending a call nobody answered is reported as a decline.
    final ringing = active.where((c) => c.callUuid == callUuid && !c.accepted).firstOrNull;
    if (ringing != null) actionsController.add(NativeCallDeclined(callUuid, ringing.push));
    ended.add(callUuid);
    active = active.where((c) => c.callUuid != callUuid).toList();
  }

  @override
  Future<void> setMuted(String callUuid, bool muted) async => mutes.add((callUuid, muted));

  @override
  Future<List<NativeCall>> activeCalls() async => active;

  @override
  Future<String?> voipToken() async => token;
}

class MockRoom extends Mock implements PiShiftRoom {}

/// A room whose events the test drives.
/// A room whose events (and, optionally, participants and connection) the test drives.
MockRoom fakeRoom(
  StreamController<LiveEvent> events, {
  StreamController<List<LiveParticipant>>? participants,
  List<LiveParticipant> Function()? current,
  StreamController<LiveConnectionState>? connection,
}) {
  final room = MockRoom();
  var speaker = false;
  when(() => room.events).thenAnswer((_) => events.stream);
  when(
    () => room.join(
      any(),
      any(),
      microphone: any(named: 'microphone'),
      camera: any(named: 'camera'),
    ),
  ).thenAnswer((_) async {});
  when(() => room.leave()).thenAnswer((_) async {});
  when(() => room.setMicrophone(any())).thenAnswer((_) async {});
  when(() => room.setCamera(any())).thenAnswer((_) async {});
  when(() => room.switchCamera()).thenAnswer((_) async {});
  when(() => room.setSpeakerOn(any())).thenAnswer((i) async => speaker = i.positionalArguments.first as bool);
  when(() => room.speakerOn).thenAnswer((_) => speaker);
  when(() => room.participants).thenAnswer((_) => (participants ?? StreamController<List<LiveParticipant>>()).stream);
  when(() => room.currentParticipants).thenAnswer((_) => current?.call() ?? const []);
  when(() => room.connectionState).thenAnswer((_) => (connection ?? StreamController<LiveConnectionState>()).stream);
  when(() => room.currentConnectionState).thenReturn(LiveConnectionState.connected);
  return room;
}

DataReceived callMessage(Map<String, Object?> message) =>
    DataReceived(data: utf8.encode(jsonEncode(message)), topic: callTopic);

Future<void> settle() => Future<void>.delayed(Duration.zero);
