import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart' as lk;

import 'agent/captions.dart';
import 'models.dart';
import 'quality.dart';
import 'room_store.dart';

/// One room, through PiShift Live:
///
/// ```dart
/// final room = PiShiftRoom();
/// await room.join(url, token, microphone: true);
/// room.participants.listen((people) => setState(() => this.people = people));
/// await room.leave();
/// ```
///
/// `url` and `token` come from your backend (PiShift Live's POST /api/v1/tokens).
class PiShiftRoom {
  PiShiftRoom({
    Uri? apiUrl,
    this.reportQuality = true,
    this.qualitySampleInterval = const Duration(seconds: 5),
    this.qualitySendInterval = const Duration(seconds: 10),
    http.Client? httpClient,
    lk.RoomOptions? roomOptions,
  }) : apiUrl = apiUrl ?? Uri.parse('https://api.live.pishift.co'),
       _httpClient = httpClient, // ignore: prefer_initializing_formals
       _roomOptions = roomOptions ?? const lk.RoomOptions(adaptiveStream: true, dynacast: true);

  /// The PiShift Live API, where quality reports go.
  final Uri apiUrl;

  /// Send connection quality to PiShift Live (shown per session in the console).
  final bool reportQuality;
  final Duration qualitySampleInterval;
  final Duration qualitySendInterval;

  final http.Client? _httpClient;
  final lk.RoomOptions _roomOptions;
  final RoomStore _store = RoomStore();
  final CaptionLog _captionLog = CaptionLog();
  final _captionsController = StreamController<List<LiveCaption>>.broadcast();
  final QualityStatsParser _parser = QualityStatsParser();

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  QualityReporter? _reporter;
  bool _leaving = false;
  bool _speakerOn = true;

  /// The underlying LiveKit room, for anything this API does not cover.
  lk.Room? get liveKitRoom => _room;

  /// Everyone in the room, the local participant first. Emits on every change.
  Stream<List<LiveParticipant>> get participants => _store.participantsStream;

  /// Identities of the people speaking now, loudest first.
  Stream<List<String>> get activeSpeakers => _store.activeSpeakersStream;
  Stream<LiveConnectionState> get connectionState => _store.connectionStateStream;

  /// Joins, leaves, media changes, reconnects, data messages.
  Stream<LiveEvent> get events => _store.events;

  /// What a voice agent in the room and the person it talks to said, oldest
  /// first. Emits as the words come; empty in rooms without an agent.
  Stream<List<LiveCaption>> get captions => _captionsController.stream;
  List<LiveCaption> get currentCaptions => _captionLog.captions;

  /// The room's voice agent, if one is in it.
  LiveParticipant? get agent => _store.participants.where((p) => p.isAgent).firstOrNull;

  List<LiveParticipant> get currentParticipants => _store.participants;
  LiveConnectionState get currentConnectionState => _store.connectionState;
  LiveParticipant? get localParticipant => _store.participants.where((p) => p.isLocal).firstOrNull;
  int get reconnects => _store.reconnects;
  bool get speakerOn => _speakerOn;

  /// Connects to the room. Turns the microphone and camera on if asked; if
  /// one cannot start, the room stays joined and [events] gets a [MediaFailed].
  Future<void> join(String url, String token, {bool microphone = false, bool camera = false}) async {
    if (_room != null) throw StateError('Already in a room: call leave() first.');
    _leaving = false;
    _store.reset();
    _parser.reset();
    _captionLog.clear();
    _store.setConnectionState(LiveConnectionState.connecting);

    final room = lk.Room(roomOptions: _roomOptions);
    _room = room;
    _listener = room.createListener()..listen(_onEvent);
    room.registerTextStreamHandler(captionTopic, _onCaption);

    try {
      await room.connect(url, token, connectOptions: const lk.ConnectOptions(autoSubscribe: true));
    } catch (e) {
      await _teardown();
      _store.setConnectionState(LiveConnectionState.disconnected);
      rethrow;
    }

    _store.setConnectionState(LiveConnectionState.connected);
    _syncAll(announce: false);

    // A missing device or a refused permission must not keep anyone out of the room.
    if (microphone) await _tryMedia('microphone', () => setMicrophone(true));
    if (camera) await _tryMedia('camera', () => setCamera(true));

    if (reportQuality) {
      _reporter = QualityReporter(
        apiUrl: apiUrl,
        token: token,
        client: _httpClient,
        sample: _sampleQuality,
        reconnects: () => _store.reconnects,
        sampleInterval: qualitySampleInterval,
        sendInterval: qualitySendInterval,
      )..start();
    }
  }

  Future<void> _tryMedia(String source, Future<void> Function() enable) async {
    if (!_canPublish) {
      _store.emit(MediaFailed(source, const PublishNotAllowedException()));
      return;
    }
    try {
      await enable();
    } catch (e) {
      _store.emit(MediaFailed(source, e));
    }
  }

  /// Leaves the room and stops the microphone and camera.
  Future<void> leave() async {
    if (_room == null) return;
    _leaving = true;
    await _reporter?.stop();
    _reporter = null;
    await _room?.disconnect();
    await _teardown();
    _store.disconnected(LiveDisconnectReason.left);
  }

  bool get _canPublish => _room?.localParticipant?.permissions.canPublish ?? false;

  /// Turns the microphone on or off (asks for permission the first time).
  /// Throws [PublishNotAllowedException] when the role cannot publish.
  Future<void> setMicrophone(bool enabled) async {
    if (enabled && _room != null && !_canPublish) throw const PublishNotAllowedException();
    await _requireRoom().localParticipant?.setMicrophoneEnabled(enabled);
    _syncLocal();
  }

  /// Turns the camera on or off. Throws [PublishNotAllowedException] when
  /// the role cannot publish.
  Future<void> setCamera(bool enabled) async {
    if (enabled && _room != null && !_canPublish) throw const PublishNotAllowedException();
    await _requireRoom().localParticipant?.setCameraEnabled(enabled);
    _syncLocal();
  }

  /// Shares the screen, or stops. Needs the platform setup for screen
  /// capture (a broadcast extension on iOS, a foreground service on Android).
  /// Throws [PublishNotAllowedException] when the role cannot share.
  Future<void> setScreenShare(bool enabled) async {
    if (enabled && _room != null && !_canPublish) throw const PublishNotAllowedException();
    await _requireRoom().localParticipant?.setScreenShareEnabled(enabled);
    _syncLocal();
  }

  /// Switches between the front and back camera.
  Future<void> switchCamera() async {
    final track = _localCameraTrack();
    if (track == null) return;
    final options = track.currentOptions;
    final position = options is lk.CameraCaptureOptions ? options.cameraPosition : lk.CameraPosition.front;
    await track.setCameraPosition(position.switched());
  }

  /// Plays sound through the loudspeaker (true) or the earpiece (false). Phones only.
  Future<void> setSpeakerOn(bool on) async {
    await lk.AudioManager.instance.setSpeakerOutputPreferred(on);
    _speakerOn = on;
  }

  /// Sends a data message to everyone, or only to some identities.
  Future<void> sendData(List<int> data, {String? topic, List<String>? identities, bool reliable = true}) async {
    await _requireRoom().localParticipant?.publishData(
      data,
      reliable: reliable,
      topic: topic,
      destinationIdentities: identities,
    );
  }

  /// Closes the streams. Call when the screen goes away.
  Future<void> dispose() async {
    await leave();
    await _store.dispose();
    await _captionsController.close();
  }

  lk.Room _requireRoom() => _room ?? (throw StateError('Not in a room: call join() first.'));

  lk.LocalVideoTrack? _localCameraTrack() {
    final pub = _room?.localParticipant?.getTrackPublicationBySource(lk.TrackSource.camera);
    final track = pub?.track;
    return track is lk.LocalVideoTrack ? track : null;
  }

  void _onEvent(lk.RoomEvent event) {
    switch (event) {
      case lk.ParticipantConnectedEvent(:final participant):
        _store.upsert(_snapshot(participant));
      case lk.ParticipantDisconnectedEvent(:final participant):
        _store.remove(participant.identity);
      case lk.ActiveSpeakersChangedEvent(:final speakers):
        _syncAll();
        _store.setActiveSpeakers(speakers.map((p) => p.identity).toList());
      case lk.RoomReconnectingEvent():
        _store.setConnectionState(LiveConnectionState.reconnecting);
      case lk.RoomReconnectedEvent():
        _store.setConnectionState(LiveConnectionState.connected);
        _syncAll(announce: false);
      case lk.RoomDisconnectedEvent(:final reason):
        if (_leaving) return;
        unawaited(_reporter?.stop());
        _reporter = null;
        unawaited(_teardown());
        _store.disconnected(_reason(reason));
      case lk.DataReceivedEvent(:final data, :final topic, :final participant):
        _store.emit(DataReceived(data: data, topic: topic, fromIdentity: participant?.identity));
      case lk.RoomMetadataChangedEvent(:final metadata):
        _store.emit(RoomMetadataChanged(metadata));
      case lk.TrackPublishedEvent(:final participant) ||
          lk.TrackUnpublishedEvent(:final participant) ||
          lk.TrackSubscribedEvent(:final participant) ||
          lk.TrackUnsubscribedEvent(:final participant):
        _store.upsert(_snapshot(participant));
      case lk.LocalTrackPublishedEvent() || lk.LocalTrackUnpublishedEvent():
        _syncLocal();
      case lk.TrackMutedEvent(:final participant) ||
          lk.TrackUnmutedEvent(:final participant) ||
          lk.ParticipantNameUpdatedEvent(:final participant) ||
          lk.ParticipantAttributesChanged(:final participant) ||
          lk.ParticipantConnectionQualityUpdatedEvent(:final participant) ||
          lk.ParticipantPermissionsUpdatedEvent(:final participant):
        _store.upsert(_snapshot(participant));
      default:
        break;
    }
  }

  void _onCaption(lk.TextStreamReader reader, String identity) {
    final info = reader.info;
    if (info == null) return;
    final segment = info.attributes['lk.segment_id'] ?? info.id;

    reader.listen(
      (chunk) {
        _captionLog.add(
          segment: segment,
          stream: info.id,
          identity: identity,
          text: utf8.decode(chunk.content, allowMalformed: true),
          isLocal: identity == _room?.localParticipant?.identity,
        );
        _publishCaptions();
      },
      // Known only at the end for an agent, whose words come as they are spoken
      onDone: () {
        if (reader.info?.attributes['lk.transcription_final'] == 'true' && _captionLog.finish(segment, identity)) {
          _publishCaptions();
        }
      },
      // A stream cut off by a lost connection: what came stays
      onError: (Object _) {},
    );
  }

  void _publishCaptions() {
    if (!_captionsController.isClosed) _captionsController.add(_captionLog.captions);
  }

  void _syncLocal() {
    final local = _room?.localParticipant;
    if (local != null) _store.upsert(_snapshot(local), announce: false);
  }

  void _syncAll({bool announce = true}) {
    final room = _room;
    if (room == null) return;
    _syncLocal();
    for (final p in room.remoteParticipants.values) {
      _store.upsert(_snapshot(p), announce: announce);
    }
  }

  LiveParticipant _snapshot(lk.Participant p) {
    lk.VideoTrack? videoTrackOf(lk.TrackSource source) {
      final track = p.getTrackPublicationBySource(source)?.track;
      return track is lk.VideoTrack && !(p.getTrackPublicationBySource(source)?.muted ?? true) ? track : null;
    }

    final attributes = Map<String, String>.of(p.attributes);
    return LiveParticipant(
      identity: p.identity,
      name: p.name,
      role: attributes['role'],
      isLocal: p is lk.LocalParticipant,
      isAgent: p.kind == lk.ParticipantKind.AGENT,
      isSpeaking: p.isSpeaking,
      audioLevel: p.audioLevel,
      microphoneEnabled: p.isMicrophoneEnabled(),
      cameraEnabled: p.isCameraEnabled(),
      screenShareEnabled: p.isScreenShareEnabled(),
      canPublish: p.permissions.canPublish,
      canPublishData: p.permissions.canPublishData,
      canSubscribe: p.permissions.canSubscribe,
      publishSources: [for (final s in p.permissions.canPublishSources) s.name.toLowerCase()],
      connectionQuality: switch (p.connectionQuality) {
        lk.ConnectionQuality.poor => LiveConnectionQuality.poor,
        lk.ConnectionQuality.good => LiveConnectionQuality.good,
        lk.ConnectionQuality.excellent => LiveConnectionQuality.excellent,
        lk.ConnectionQuality.lost => LiveConnectionQuality.lost,
        _ => LiveConnectionQuality.unknown,
      },
      attributes: attributes,
      cameraTrack: videoTrackOf(lk.TrackSource.camera),
      screenShareTrack: videoTrackOf(lk.TrackSource.screenShareVideo),
    );
  }

  /// One sample from the RTP senders and receivers' stats (they include the
  /// selected candidate pair, so the connection type comes along).
  Future<QualitySample?> _sampleQuality() async {
    final room = _room;
    if (room == null || _store.connectionState != LiveConnectionState.connected) return null;

    final transports = <String, List<StatsEntry>>{};
    Future<void> collect(String key, Future<List<dynamic>>? stats) async {
      if (stats == null) return;
      try {
        transports[key] = [
          for (final r in await stats)
            (id: '${r.id}', type: '${r.type}', values: Map<String, dynamic>.from(r.values as Map)),
        ];
      } catch (_) {
        // A track that just went away: skip it this time.
      }
    }

    for (final pub in room.localParticipant?.trackPublications.values ?? const <lk.LocalTrackPublication>[]) {
      final sender = pub.track?.sender;
      if (sender != null) await collect('up:${pub.sid}', sender.getStats());
    }
    var receivers = 0;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.trackPublications.values) {
        final receiver = pub.track?.receiver;
        if (receiver == null || receivers >= 6) continue;
        receivers++;
        await collect('down:${pub.sid}', receiver.getStats());
      }
    }

    if (transports.isEmpty) return null;
    return _parser.parse(transports);
  }

  Future<void> _teardown() async {
    await _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    await room?.dispose();
  }

  static LiveDisconnectReason _reason(lk.DisconnectReason? reason) => switch (reason) {
    lk.DisconnectReason.clientInitiated => LiveDisconnectReason.left,
    lk.DisconnectReason.participantRemoved => LiveDisconnectReason.removed,
    lk.DisconnectReason.roomDeleted => LiveDisconnectReason.roomClosed,
    lk.DisconnectReason.duplicateIdentity => LiveDisconnectReason.duplicateIdentity,
    lk.DisconnectReason.joinFailure ||
    lk.DisconnectReason.signalingConnectionFailure ||
    lk.DisconnectReason.reconnectAttemptsExceeded => LiveDisconnectReason.connectionLost,
    _ => LiveDisconnectReason.unknown,
  };
}

/// The participant's role does not allow sending audio or video.
class PublishNotAllowedException implements Exception {
  const PublishNotAllowedException();

  @override
  String toString() => 'This role cannot send audio or video.';
}
