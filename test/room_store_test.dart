import 'package:flutter_test/flutter_test.dart';
import 'package:pishift_live/pishift_live.dart';

void main() {
  late RoomStore store;
  late List<LiveEvent> events;
  late List<List<LiveParticipant>> emissions;

  setUp(() {
    store = RoomStore();
    events = [];
    emissions = [];
    store.events.listen(events.add);
    store.participantsStream.listen(emissions.add);
  });

  tearDown(() => store.dispose());

  const local = LiveParticipant(identity: 'me', isLocal: true, microphoneEnabled: true);
  const amina = LiveParticipant(identity: 'amina', name: 'Amina', role: 'host');

  test('a new remote participant is announced, the local one is not', () async {
    store.upsert(local);
    store.upsert(amina);
    await pumpEventQueue();

    expect(events.whereType<ParticipantJoined>().map((e) => e.participant.identity), ['amina']);
    expect(store.participants.map((p) => p.identity), ['me', 'amina']);
  });

  test('the local participant is always first', () async {
    store.upsert(amina);
    store.upsert(local);

    expect(store.participants.first.isLocal, isTrue);
  });

  test('an unchanged update emits nothing', () async {
    store.upsert(amina);
    store.upsert(const LiveParticipant(identity: 'amina', name: 'Amina', role: 'host'));
    await pumpEventQueue();

    expect(emissions, hasLength(1));
  });

  test('microphone and camera changes are reported', () async {
    store.upsert(amina);
    store.upsert(const LiveParticipant(identity: 'amina', name: 'Amina', role: 'host', microphoneEnabled: true));
    store.upsert(
      const LiveParticipant(
        identity: 'amina',
        name: 'Amina',
        role: 'host',
        microphoneEnabled: true,
        cameraEnabled: true,
      ),
    );
    await pumpEventQueue();

    final changes = events.whereType<ParticipantMediaChanged>().toList();
    expect(changes, hasLength(2));
    expect(changes[0].microphoneChanged, isTrue);
    expect(changes[0].cameraChanged, isFalse);
    expect(changes[1].cameraChanged, isTrue);
    expect(store.participant('amina')!.isMuted, isFalse);
  });

  test('joining with people already in the room does not announce them', () async {
    store.upsert(amina, announce: false);
    await pumpEventQueue();

    expect(events, isEmpty);
    expect(store.participants, hasLength(1));
  });

  test('leaving removes the participant and stops them speaking', () async {
    final speakers = <List<String>>[];
    store.activeSpeakersStream.listen(speakers.add);
    store.upsert(amina);
    store.setActiveSpeakers(['amina']);
    store.remove('amina');
    store.remove('nobody');
    await pumpEventQueue();

    expect(events.whereType<ParticipantLeft>().single.participant.identity, 'amina');
    expect(store.participants, isEmpty);
    expect(speakers, [
      ['amina'],
      <String>[],
    ]);
  });

  test('active speakers mark speaking and ignore unknown identities', () async {
    store.upsert(local);
    store.upsert(amina);
    store.setActiveSpeakers(['amina', 'ghost']);

    expect(store.activeSpeakers, ['amina']);
    expect(store.participant('amina')!.isSpeaking, isTrue);
    expect(store.participant('me')!.isSpeaking, isFalse);

    store.setActiveSpeakers(['me']);
    expect(store.participant('amina')!.isSpeaking, isFalse);
    expect(store.participant('me')!.isSpeaking, isTrue);
  });

  test('reconnects are counted and reported', () async {
    final states = <LiveConnectionState>[];
    store.connectionStateStream.listen(states.add);

    store.setConnectionState(LiveConnectionState.connecting);
    store.setConnectionState(LiveConnectionState.connected);
    store.setConnectionState(LiveConnectionState.reconnecting);
    store.setConnectionState(LiveConnectionState.connected);
    store.setConnectionState(LiveConnectionState.reconnecting);
    store.setConnectionState(LiveConnectionState.connected);
    store.setConnectionState(LiveConnectionState.connected);
    await pumpEventQueue();

    expect(states, [
      LiveConnectionState.connecting,
      LiveConnectionState.connected,
      LiveConnectionState.reconnecting,
      LiveConnectionState.connected,
      LiveConnectionState.reconnecting,
      LiveConnectionState.connected,
    ]);
    expect(store.reconnects, 2);
    expect(events.whereType<Reconnecting>(), hasLength(2));
    expect(events.whereType<Reconnected>().map((e) => e.reconnects), [1, 2]);
  });

  test('connecting for the first time is not a reconnect', () async {
    store.setConnectionState(LiveConnectionState.connecting);
    store.setConnectionState(LiveConnectionState.connected);
    await pumpEventQueue();

    expect(store.reconnects, 0);
    expect(events.whereType<Reconnected>(), isEmpty);
  });

  test('disconnecting clears the room and gives the reason', () async {
    store.upsert(local);
    store.upsert(amina);
    store.setConnectionState(LiveConnectionState.connected);
    store.disconnected(LiveDisconnectReason.removed);
    await pumpEventQueue();

    expect(store.participants, isEmpty);
    expect(store.connectionState, LiveConnectionState.disconnected);
    expect((events.last as Disconnected).reason, LiveDisconnectReason.removed);
    expect(emissions.last, isEmpty);
  });

  test('reset starts the reconnect count again', () {
    store.setConnectionState(LiveConnectionState.connected);
    store.setConnectionState(LiveConnectionState.reconnecting);
    store.setConnectionState(LiveConnectionState.connected);
    store.reset();

    expect(store.reconnects, 0);
  });

  test('a change of publish permission is a change', () async {
    store.upsert(amina);
    store.upsert(const LiveParticipant(identity: 'amina', name: 'Amina', role: 'host', canPublish: false));
    await pumpEventQueue();

    expect(emissions, hasLength(2));
    expect(store.participant('amina')!.canPublish, isFalse);
  });

  test('display name falls back to the identity', () {
    expect(amina.displayName, 'Amina');
    expect(local.displayName, 'me');
  });
}
