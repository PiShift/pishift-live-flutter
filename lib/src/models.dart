import 'package:livekit_client/livekit_client.dart' show VideoTrack;
import 'package:meta/meta.dart';

/// Where the connection to the room stands.
enum LiveConnectionState {
  disconnected,
  connecting,
  connected,

  /// The network dropped; the SDK is reconnecting on its own.
  reconnecting,
}

/// LiveKit's own estimate of a participant's connection.
enum LiveConnectionQuality { unknown, poor, good, excellent, lost }

/// What a voice agent is doing.
enum LiveAgentState {
  /// In the room, not ready yet.
  joining,
  listening,

  /// Working out its answer.
  thinking,
  speaking,
}

/// Someone in the room, as a plain immutable value.
@immutable
class LiveParticipant {
  const LiveParticipant({
    required this.identity,
    this.name = '',
    this.role,
    this.isLocal = false,
    this.isAgent = false,
    this.isSpeaking = false,
    this.audioLevel = 0,
    this.microphoneEnabled = false,
    this.cameraEnabled = false,
    this.screenShareEnabled = false,
    this.connectionQuality = LiveConnectionQuality.unknown,
    this.canPublish = true,
    this.canPublishData = true,
    this.canSubscribe = true,
    this.publishSources = const [],
    this.attributes = const {},
    this.cameraTrack,
    this.screenShareTrack,
  });

  final String identity;
  final String name;

  /// The project role in the token (`host`, `viewer`, …).
  final String? role;
  final bool isLocal;

  /// A voice agent, not a person. LiveKit says so; a participant can't claim it.
  final bool isAgent;
  final bool isSpeaking;

  /// 0.0–1.0.
  final double audioLevel;
  final bool microphoneEnabled;
  final bool cameraEnabled;
  final bool screenShareEnabled;
  final LiveConnectionQuality connectionQuality;

  /// Whether this person's role lets them send audio and video.
  final bool canPublish;

  /// Whether they may send data messages (chat, reactions).
  final bool canPublishData;

  /// Whether they receive the others' audio and video (false while waiting
  /// in a meeting's lobby).
  final bool canSubscribe;

  /// What they may publish when [canPublish] is true, in lower case
  /// (`camera`, `microphone`, `screen_share`, …); empty means everything.
  final List<String> publishSources;
  final Map<String, String> attributes;

  /// Render with `VideoTrackRenderer(participant.cameraTrack!)`.
  final VideoTrack? cameraTrack;
  final VideoTrack? screenShareTrack;

  /// The name, or the identity when no name was set.
  String get displayName => name.isEmpty ? identity : name;

  bool get isMuted => !microphoneEnabled;

  /// What the agent is doing; null for people.
  LiveAgentState? get agentState => !isAgent
      ? null
      : switch (attributes['lk.agent.state']) {
          'listening' || 'idle' => LiveAgentState.listening,
          'thinking' => LiveAgentState.thinking,
          'speaking' => LiveAgentState.speaking,
          _ => LiveAgentState.joining,
        };

  /// Whether they may publish [source] (`camera`, `microphone`, `screen_share`).
  bool mayPublish(String source) => canPublish && (publishSources.isEmpty || publishSources.contains(source));

  LiveParticipant copyWith({bool? isSpeaking, double? audioLevel}) => LiveParticipant(
    identity: identity,
    name: name,
    role: role,
    isLocal: isLocal,
    isAgent: isAgent,
    isSpeaking: isSpeaking ?? this.isSpeaking,
    audioLevel: audioLevel ?? this.audioLevel,
    microphoneEnabled: microphoneEnabled,
    cameraEnabled: cameraEnabled,
    screenShareEnabled: screenShareEnabled,
    connectionQuality: connectionQuality,
    canPublish: canPublish,
    canPublishData: canPublishData,
    canSubscribe: canSubscribe,
    publishSources: publishSources,
    attributes: attributes,
    cameraTrack: cameraTrack,
    screenShareTrack: screenShareTrack,
  );

  /// Same identity and same state worth telling the app about.
  @override
  bool operator ==(Object other) =>
      other is LiveParticipant &&
      other.identity == identity &&
      other.name == name &&
      other.role == role &&
      other.isLocal == isLocal &&
      other.isAgent == isAgent &&
      other.isSpeaking == isSpeaking &&
      other.microphoneEnabled == microphoneEnabled &&
      other.cameraEnabled == cameraEnabled &&
      other.screenShareEnabled == screenShareEnabled &&
      other.connectionQuality == connectionQuality &&
      other.canPublish == canPublish &&
      other.canPublishData == canPublishData &&
      other.canSubscribe == canSubscribe &&
      _listEquals(other.publishSources, publishSources) &&
      identical(other.cameraTrack, cameraTrack) &&
      identical(other.screenShareTrack, screenShareTrack) &&
      _mapEquals(other.attributes, attributes);

  @override
  int get hashCode => Object.hash(
    identity,
    name,
    role,
    isLocal,
    isSpeaking,
    microphoneEnabled,
    cameraEnabled,
    screenShareEnabled,
    connectionQuality,
    canPublish,
    cameraTrack,
    screenShareTrack,
  );

  @override
  String toString() =>
      'LiveParticipant($identity${isLocal ? ', local' : ''}, mic: $microphoneEnabled, camera: $cameraEnabled, speaking: $isSpeaking)';
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

/// Why the room was left.
enum LiveDisconnectReason {
  /// `leave()` was called.
  left,

  /// Removed by the app's backend.
  removed,

  /// The room was closed.
  roomClosed,

  /// The same identity joined from somewhere else.
  duplicateIdentity,

  /// Reconnecting failed.
  connectionLost,
  unknown,
}

/// Something that happened in the room.
sealed class LiveEvent {
  const LiveEvent();
}

class ParticipantJoined extends LiveEvent {
  const ParticipantJoined(this.participant);
  final LiveParticipant participant;
}

class ParticipantLeft extends LiveEvent {
  const ParticipantLeft(this.participant);
  final LiveParticipant participant;
}

/// Someone's microphone or camera turned on or off.
class ParticipantMediaChanged extends LiveEvent {
  const ParticipantMediaChanged(this.participant, {required this.microphoneChanged, required this.cameraChanged});
  final LiveParticipant participant;
  final bool microphoneChanged;
  final bool cameraChanged;
}

class Reconnecting extends LiveEvent {
  const Reconnecting();
}

class Reconnected extends LiveEvent {
  const Reconnected({required this.reconnects});

  /// How many times this session reconnected so far.
  final int reconnects;
}

class Disconnected extends LiveEvent {
  const Disconnected(this.reason);
  final LiveDisconnectReason reason;
}

/// A data message from someone in the room (or the app's backend).
class DataReceived extends LiveEvent {
  const DataReceived({required this.data, this.topic, this.fromIdentity});
  final List<int> data;
  final String? topic;
  final String? fromIdentity;
}

/// The microphone or camera could not start (no permission, no device).
/// The room stays joined.
class MediaFailed extends LiveEvent {
  const MediaFailed(this.source, this.error);

  /// `microphone` or `camera`.
  final String source;
  final Object error;
}

/// The room's metadata changed (set by the app's backend).
class RoomMetadataChanged extends LiveEvent {
  const RoomMetadataChanged(this.metadata);
  final String? metadata;
}
