import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';

import '../room.dart';
import 'call.dart';
import 'call_push.dart';
import 'native_call_ui.dart';

/// What your backend returns when someone starts or answers a call: the
/// `join` object from PiShift Live's start or accept response.
@immutable
class CallJoin {
  const CallJoin({required this.url, required this.token});

  factory CallJoin.fromJson(Map<String, dynamic> json) =>
      CallJoin(url: json['url'] as String, token: json['token'] as String);

  final String url;
  final String token;
}

/// Incoming and outgoing calls with the phone's own call screen.
///
/// Incoming calls ring through CallKit on iOS (from a PushKit VoIP push) and
/// a full-screen notification on Android (from an FCM data push), even when
/// the app is closed. When the person answers, [answer] asks your backend to
/// accept the call and returns the join token; the SDK joins the call room
/// and hands you the [PiShiftCall] on [calls].
///
/// ```dart
/// final calls = PiShiftCalls(
///   answer: (push) async => CallJoin.fromJson(await api.post('/calls/${push.callId}/accept')),
///   decline: (push) => api.post('/calls/${push.callId}/decline'),
///   hangUp: (call) => api.post('/calls/${call.callId}/end'),
/// );
/// await calls.start();
/// calls.calls.listen((call) => navigator.push(CallScreen(call)));
/// ```
class PiShiftCalls {
  PiShiftCalls({
    required this.answer,
    required this.decline,
    this.hangUp,
    this.style = const IncomingCallStyle(),
    NativeCallUi? ui,
    PiShiftRoom Function()? roomFactory,
  }) : _ui = ui ?? const PluginCallUi(),
       _roomFactory = roomFactory ?? PiShiftRoom.new;

  /// Asks your backend to accept the call for this person; returns the join, or null if it can't.
  final Future<CallJoin?> Function(CallPush push) answer;

  /// Asks your backend to decline the call for this person.
  ///
  /// When a stop push arrives in a background isolate (Android's background
  /// FCM handler), the system may still report the stopped ring as a decline,
  /// so this can run for a call that is already over: your backend then gets
  /// `invalid_transition` from PiShift Live, which is safe to ignore.
  final Future<void> Function(CallPush push) decline;

  /// Asks your backend to end the call (someone hung up on this device).
  final Future<void> Function(PiShiftCall call)? hangUp;

  final IncomingCallStyle style;
  final NativeCallUi _ui;
  final PiShiftRoom Function() _roomFactory;
  final _calls = StreamController<PiShiftCall>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  final _voipTokens = StreamController<String>.broadcast();
  final _handled = <String>{};

  /// Calls whose ringing a push stopped. The system reports ending an
  /// unanswered call as a decline; that one is not the person declining.
  static final _stoppedByPush = <String>{};
  StreamSubscription<NativeCallAction>? _actions;
  PiShiftCall? _current;

  /// Calls answered or placed on this device, ready to show.
  Stream<PiShiftCall> get calls => _calls.stream;

  /// Failures while answering or declining (e.g. your backend refused).
  Stream<Object> get errors => _errors.stream;

  /// New iOS PushKit tokens: send them to your backend.
  Stream<String> get voipTokenChanges => _voipTokens.stream;

  /// The call in progress on this device, if any.
  PiShiftCall? get current => _current;

  /// Starts listening to the call screen. Call it once, early (e.g. in main):
  /// a call answered while the app was closed is picked up here.
  Future<void> start() async {
    _actions ??= _ui.actions.listen(_onAction);
    for (final call in await _ui.activeCalls()) {
      if (call.accepted && _current?.callUuid != call.callUuid) {
        try {
          await _accept(call.callUuid, call.push);
        } catch (error) {
          if (!_errors.isClosed) _errors.add(error);
        }
      }
    }
  }

  /// Asks for the microphone (and the camera, for video calls) while the app
  /// is on screen. Call it before the first call, e.g. right after sign-in:
  /// a call answered on the lock screen cannot show the permission prompt and
  /// would start with the microphone off. Returns false if the microphone was
  /// refused (the camera is optional).
  static Future<bool> requestPermissions({bool camera = false}) => mediaProbe(camera);

  /// What [requestPermissions] runs: opens the microphone (and camera) once,
  /// which makes the system ask, then closes them. Replace it in tests.
  @visibleForTesting
  static Future<bool> Function(bool camera) mediaProbe = _openMediaOnce;

  static Future<bool> _openMediaOnce(bool camera) async {
    try {
      final microphone = await lk.LocalAudioTrack.create();
      await microphone.stop();
    } catch (_) {
      return false;
    }
    if (camera) {
      try {
        final video = await lk.LocalVideoTrack.createCameraTrack();
        await video.stop();
      } catch (_) {
        // A refused camera still lets voice calls work.
      }
    }
    return true;
  }

  /// The iOS PushKit token to register with your backend (null on Android,
  /// where calls arrive through FCM).
  Future<String?> voipToken() => _ui.voipToken();

  /// Shows or stops the incoming-call screen for a PiShift Live call push.
  /// Call it from your FCM message handlers, the background one included:
  ///
  /// ```dart
  /// @pragma('vm:entry-point')
  /// Future<void> onBackgroundMessage(RemoteMessage message) =>
  ///     PiShiftCalls.handlePush(message.data);
  /// ```
  ///
  /// Returns false for messages that are not PiShift Live call pushes.
  static Future<bool> handlePush(
    Map<dynamic, dynamic> message, {
    IncomingCallStyle style = const IncomingCallStyle(),
    NativeCallUi ui = const PluginCallUi(),
    DateTime? now,
  }) async {
    final push = CallPush.parse(message);
    if (push == null) return false;

    final native = (await ui.activeCalls()).where((c) => c.callUuid == push.callUuid).firstOrNull;

    if (push.isRinging) {
      // A late push (the ring is over) or a repeat of one already showing rings nothing.
      if (native == null && push.ringsFor(now) > Duration.zero) {
        await ui.showIncoming(push, style);
      }
    } else if (push.stopsRinging && native != null && !native.accepted) {
      // Answered on another device, cancelled by the caller, or missed: stop ringing here.
      // A call answered on this device keeps going.
      _stoppedByPush.add(push.callUuid);
      await ui.end(push.callUuid);
    }

    return true;
  }

  /// A call id (a ULID, as PiShift Live gives it) as the UUID the phone's
  /// call screen uses: the same as `call_uuid` in call pushes.
  static String uuidFor(String callId) {
    const alphabet = '0123456789abcdefghjkmnpqrstvwxyz';
    final id = callId.toLowerCase();
    if (id.length != 26) throw FormatException('Not a call id', callId);
    var value = BigInt.zero;
    for (final char in id.split('')) {
      final digit = alphabet.indexOf(char);
      if (digit < 0) throw FormatException('Not a call id', callId);
      value = (value << 5) | BigInt.from(digit);
    }
    final hex = value.toRadixString(16).padLeft(32, '0');
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// Shows a call you started through your backend (with its `join`) as a
  /// system call, joins its room, and hands it to you on [calls] too.
  Future<PiShiftCall> place({
    required String callId,
    required String calleeName,
    required CallJoin join,
    String? callUuid,
    bool video = false,
  }) async {
    callUuid ??= uuidFor(callId);
    await _ui.startOutgoing(callUuid: callUuid, calleeName: calleeName, video: video);
    final call = _newCall(callId: callId, callUuid: callUuid, peerName: calleeName, video: video, outgoing: true);
    await call.join(join.url, join.token);
    return call;
  }

  Future<void> dispose() async {
    await _actions?.cancel();
    _actions = null;
    await _current?.systemEnded(const CallEnd('ended', reason: 'app_closed'));
    await _calls.close();
    await _errors.close();
    await _voipTokens.close();
  }

  Future<void> _onAction(NativeCallAction action) async {
    try {
      switch (action) {
        case NativeCallAccepted(:final callUuid, :final push):
          // On iOS, marking an outgoing call connected makes the plugin answer
          // it in CallKit, which comes back here as an accept: the call is
          // already in progress on this device, so there is nothing to answer.
          if (_current?.callUuid == callUuid && !_current!.isOver) break;
          await _accept(callUuid, push);
        case NativeCallDeclined(:final callUuid, :final push):
          final known = push ?? await _pushFor(callUuid);
          if (_stoppedByPush.remove(callUuid)) break;
          if (known != null && _handled.add('decline:$callUuid')) await decline(known);
        case NativeCallEnded(:final callUuid):
          if (_current?.callUuid == callUuid) await _current!.hangUp();
        case NativeCallMuteToggled(:final callUuid, :final muted):
          if (_current?.callUuid == callUuid) await _current!.systemMuted(muted);
        case NativeCallTimedOut():
          break; // PiShift Live marks the call missed on its own.
        case VoipTokenUpdated():
          final token = await _ui.voipToken();
          if (token != null && !_voipTokens.isClosed) _voipTokens.add(token);
      }
    } catch (error) {
      if (!_errors.isClosed) _errors.add(error);
    }
  }

  Future<void> _accept(String callUuid, CallPush? push) async {
    if (!_handled.add('accept:$callUuid')) return;
    final known = push ?? await _pushFor(callUuid);
    if (known == null) {
      await _ui.end(callUuid);
      return;
    }

    final CallJoin? join;
    try {
      join = await answer(known);
    } catch (error) {
      await _ui.end(callUuid);
      rethrow;
    }
    if (join == null) {
      await _ui.end(callUuid);
      return;
    }

    final call = _newCall(
      callId: known.callId,
      callUuid: callUuid,
      peerName: known.callerName,
      video: known.video,
      outgoing: false,
    );
    await call.join(join.url, join.token);
  }

  PiShiftCall _newCall({
    required String callId,
    required String callUuid,
    required String peerName,
    required bool video,
    required bool outgoing,
  }) {
    final call = PiShiftCall(
      callId: callId,
      callUuid: callUuid,
      peerName: peerName,
      video: video,
      outgoing: outgoing,
      room: _roomFactory(),
      ui: _ui,
      onHangUp: hangUp,
    );
    _current = call;
    unawaited(
      call.ended.then((_) {
        if (identical(_current, call)) _current = null;
      }),
    );
    if (!_calls.isClosed) _calls.add(call);
    return call;
  }

  Future<CallPush?> _pushFor(String callUuid) async =>
      (await _ui.activeCalls()).where((c) => c.callUuid == callUuid).firstOrNull?.push;
}
