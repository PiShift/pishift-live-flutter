import 'dart:async';

import 'models.dart';

/// The room's state as plain values, independent of LiveKit so it can be
/// tested on its own. [PiShiftRoom] feeds it; apps read its streams.
class RoomStore {
  final Map<String, LiveParticipant> _participants = {};
  List<String> _activeSpeakers = const [];
  LiveConnectionState _connection = LiveConnectionState.disconnected;
  int _reconnects = 0;

  final _participantsController = StreamController<List<LiveParticipant>>.broadcast();
  final _speakersController = StreamController<List<String>>.broadcast();
  final _connectionController = StreamController<LiveConnectionState>.broadcast();
  final _eventsController = StreamController<LiveEvent>.broadcast();

  /// Everyone in the room, the local participant first, then by join order.
  List<LiveParticipant> get participants {
    final all = _participants.values.toList();
    final local = all.where((p) => p.isLocal);
    return List.unmodifiable([...local, ...all.where((p) => !p.isLocal)]);
  }

  LiveParticipant? participant(String identity) => _participants[identity];

  /// Identities of the people speaking now, loudest first.
  List<String> get activeSpeakers => _activeSpeakers;
  LiveConnectionState get connectionState => _connection;

  /// Reconnects since joining.
  int get reconnects => _reconnects;

  Stream<List<LiveParticipant>> get participantsStream => _participantsController.stream;
  Stream<List<String>> get activeSpeakersStream => _speakersController.stream;
  Stream<LiveConnectionState> get connectionStateStream => _connectionController.stream;
  Stream<LiveEvent> get events => _eventsController.stream;

  /// Adds or updates someone. Emits only when something changed.
  void upsert(LiveParticipant next, {bool announce = true}) {
    final previous = _participants[next.identity];
    if (previous == next) return;
    _participants[next.identity] = next;

    if (previous == null) {
      if (announce && !next.isLocal) _emit(ParticipantJoined(next));
    } else {
      final mic = previous.microphoneEnabled != next.microphoneEnabled;
      final camera = previous.cameraEnabled != next.cameraEnabled;
      if (mic || camera) _emit(ParticipantMediaChanged(next, microphoneChanged: mic, cameraChanged: camera));
    }
    _participantsController.add(participants);
  }

  void remove(String identity) {
    final previous = _participants.remove(identity);
    if (previous == null) return;
    if (_activeSpeakers.contains(identity)) setActiveSpeakers(_activeSpeakers.where((i) => i != identity).toList());
    _emit(ParticipantLeft(previous));
    _participantsController.add(participants);
  }

  /// Marks who speaks now; everyone else stops speaking.
  void setActiveSpeakers(List<String> identities) {
    var changed = false;
    for (final p in _participants.values.toList()) {
      final speaking = identities.contains(p.identity);
      if (p.isSpeaking != speaking) {
        _participants[p.identity] = p.copyWith(isSpeaking: speaking, audioLevel: speaking ? p.audioLevel : 0);
        changed = true;
      }
    }
    final known = identities.where(_participants.containsKey).toList(growable: false);
    if (!_listEquals(known, _activeSpeakers)) {
      _activeSpeakers = List.unmodifiable(known);
      _speakersController.add(_activeSpeakers);
    }
    if (changed) _participantsController.add(participants);
  }

  void setConnectionState(LiveConnectionState next) {
    if (next == _connection) return;
    final previous = _connection;
    _connection = next;
    _connectionController.add(next);

    if (next == LiveConnectionState.reconnecting) {
      _emit(const Reconnecting());
    } else if (previous == LiveConnectionState.reconnecting && next == LiveConnectionState.connected) {
      _reconnects++;
      _emit(Reconnected(reconnects: _reconnects));
    }
  }

  /// Left the room: clears everyone and reports why.
  void disconnected(LiveDisconnectReason reason) {
    _participants.clear();
    _activeSpeakers = const [];
    setConnectionState(LiveConnectionState.disconnected);
    _participantsController.add(const []);
    _speakersController.add(const []);
    _emit(Disconnected(reason));
  }

  /// Back to a fresh state before joining again.
  void reset() {
    _participants.clear();
    _activeSpeakers = const [];
    _reconnects = 0;
  }

  void emit(LiveEvent event) => _emit(event);

  void _emit(LiveEvent event) {
    if (!_eventsController.isClosed) _eventsController.add(event);
  }

  Future<void> dispose() async {
    await Future.wait([
      _participantsController.close(),
      _speakersController.close(),
      _connectionController.close(),
      _eventsController.close(),
    ]);
  }
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
