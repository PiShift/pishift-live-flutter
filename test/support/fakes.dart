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
  StreamController<List<LiveCaption>>? captions,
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
  when(() => room.captions).thenAnswer((_) => (captions ?? StreamController<List<LiveCaption>>()).stream);
  when(() => room.currentCaptions).thenReturn(const []);
  when(() => room.currentConnectionState).thenReturn(LiveConnectionState.connected);
  return room;
}

DataReceived callMessage(Map<String, Object?> message) =>
    DataReceived(data: utf8.encode(jsonEncode(message)), topic: callTopic);

Future<void> settle() => Future<void>.delayed(Duration.zero);

/// A room for the UI kits: participants, connection and events the test
/// drives, plus data messages it records.
class KitRoom {
  KitRoom(this.people) {
    room = fakeRoom(
      events,
      participants: participantsController,
      current: () => people,
      connection: connection,
      captions: captions,
    );
    when(() => room.localParticipant).thenAnswer((_) => people.where((p) => p.isLocal).firstOrNull);
    when(
      () => room.sendData(
        any(),
        topic: any(named: 'topic'),
        identities: any(named: 'identities'),
        reliable: any(named: 'reliable'),
      ),
    ).thenAnswer(
      (i) async =>
          sent.add((i.namedArguments[#topic] as String?, utf8.decode(i.positionalArguments.first as List<int>))),
    );
    when(() => room.setScreenShare(any())).thenAnswer((_) async {});
  }

  final events = StreamController<LiveEvent>.broadcast();
  final participantsController = StreamController<List<LiveParticipant>>.broadcast();
  final connection = StreamController<LiveConnectionState>.broadcast();
  final captions = StreamController<List<LiveCaption>>.broadcast();
  final sent = <(String?, String)>[];
  late final MockRoom room;
  List<LiveParticipant> people;

  /// Replaces everyone and tells the room.
  void set(List<LiveParticipant> next) {
    people = next;
    participantsController.add(next);
  }

  /// Changes one person.
  void update(String identity, LiveParticipant Function(LiveParticipant p) change) =>
      set([for (final p in people) p.identity == identity ? change(p) : p]);

  /// A data message from someone.
  void data(String topic, Map<String, Object?> message, {String? from}) =>
      events.add(DataReceived(data: utf8.encode(jsonEncode(message)), topic: topic, fromIdentity: from));
}

/// A participant with stage attributes and permissions, for tests.
LiveParticipant person(
  String identity, {
  String? name,
  String? role,
  bool local = false,
  String? stage,
  int? seat,
  String? hand,
  bool mic = false,
  bool camera = false,
  bool screen = false,
  bool speaking = false,
  bool canPublish = false,
  bool canPublishData = true,
  List<String> sources = const [],
}) => LiveParticipant(
  identity: identity,
  name: name ?? identity,
  role: role,
  isLocal: local,
  microphoneEnabled: mic,
  cameraEnabled: camera,
  screenShareEnabled: screen,
  isSpeaking: speaking,
  canPublish: canPublish,
  canPublishData: canPublishData,
  publishSources: sources,
  attributes: {'role': ?role, 'stage': ?stage, if (seat != null) 'seat': '$seat', 'hand': ?hand},
);
