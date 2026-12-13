import 'dart:async';
import 'dart:convert';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';

import '../models.dart';
import '../room.dart';
import 'native_call_ui.dart';

/// Where a call is, as this device sees it.
enum CallStatus {
  /// You called; the other side is ringing.
  ringing,

  /// Joining the call room.
  connecting,

  /// Talking.
  connected,

  /// Over (see [PiShiftCall.ended] for why).
  ended,
}

/// How a call ended.
@immutable
class CallEnd {
  const CallEnd(this.state, {this.reason, this.byMe = false});

  /// ended, declined, busy, missed, cancelled or failed.
  final String state;

  /// e.g. ended_by_participant, no_answer, everyone_left, connection_lost.
  final String? reason;

  /// Hung up on this device.
  final bool byMe;

  @override
  String toString() => 'CallEnd($state${reason == null ? '' : ', $reason'}${byMe ? ', by me' : ''})';
}

/// The data-message topic PiShift Live uses for call changes in the call room.
const callTopic = 'pishift.call';

const _finalStates = {'ended', 'declined', 'busy', 'missed', 'cancelled', 'failed'};

/// One call on this device: its room (media, participants), its state, and
/// how it ended. The native call UI follows it: when the other side hangs up,
/// declines or the call is missed, the room is left and the system call ends.
class PiShiftCall {
  PiShiftCall({
    required this.callId,
    required this.callUuid,
    required this.peerName,
    required this.video,
    required this.outgoing,
    required this.room,
    required NativeCallUi ui,
    Future<void> Function(PiShiftCall call)? onHangUp,
  }) : _ui = ui,
       _onHangUp = onHangUp,
       _status = outgoing ? CallStatus.ringing : CallStatus.connecting;

  final String callId;
  final String callUuid;

  /// The caller's name on an incoming call, the callee's on one you placed.
  final String peerName;
  final bool video;
  final bool outgoing;

  /// The call room: participants, video tracks and media controls.
  final PiShiftRoom room;

  final NativeCallUi _ui;
  final Future<void> Function(PiShiftCall call)? _onHangUp;
  final _statusController = StreamController<CallStatus>.broadcast();
  final _microphoneController = StreamController<bool>.broadcast();
  final _ended = Completer<CallEnd>();
  StreamSubscription<LiveEvent>? _events;
  CallStatus _status;
  bool _muted = false;
  bool _microphoneFailed = false;
  bool _hangingUp = false;
  bool _finishing = false;

  CallStatus get status => _status;
  Stream<CallStatus> get statusChanges => _statusController.stream;

  /// Completes once, when the call is over for this device.
  Future<CallEnd> get ended => _ended.future;
  bool get isOver => _finishing;

  /// The microphone could not start (most often: permission not given yet,
  /// e.g. a call answered on the lock screen, where the prompt cannot show).
  /// The other side hears nothing until [retryMicrophone] works.
  bool get microphoneFailed => _microphoneFailed;
  Stream<bool> get microphoneFailedChanges => _microphoneController.stream;
  bool get muted => _muted;
  bool get speakerOn => room.speakerOn;

  /// Joins the call room with the token from your backend (start or accept).
  Future<void> join(String url, String token) async {
    _events = room.events.listen(_onRoomEvent);
    try {
      await room.join(url, token, microphone: true, camera: video);
    } catch (error) {
      await _finish(const CallEnd('failed', reason: 'join_failed'));
      rethrow;
    }
    if (isOver) return;
    // Like the phone app: voice calls start on the earpiece, video calls on the loudspeaker.
    await room.setSpeakerOn(video);
    if (!outgoing) {
      await _ui.setConnected(callUuid);
      _setStatus(CallStatus.connected);
    }
  }

  /// Hangs up on this device. Your backend's [PiShiftCalls] `hangUp` callback
  /// tells PiShift Live, which ends the call for everyone.
  ///
  /// Your backend is told first (waiting at most [hangUpWait]), so PiShift Live
  /// records who ended the call, then the room is left.
  Future<void> hangUp() async {
    if (isOver || _hangingUp) return;
    _hangingUp = true;
    Object? failure;
    StackTrace? stack;
    try {
      await _onHangUp?.call(this).timeout(hangUpWait);
    } on TimeoutException {
      // Leave anyway: PiShift Live ends the call when everyone has left.
    } catch (error, trace) {
      failure = error;
      stack = trace;
    }
    await _finish(const CallEnd('ended', reason: 'ended_by_participant', byMe: true));
    if (failure != null) Error.throwWithStackTrace(failure, stack!);
  }

  /// How long [hangUp] waits for your backend before leaving the room.
  static const hangUpWait = Duration(seconds: 3);

  Future<void> setMuted(bool muted) async {
    if (!muted) {
      await retryMicrophone();
      return;
    }
    _muted = true;
    await room.setMicrophone(false);
    await _ui.setMuted(callUuid, true);
  }

  /// Turns the microphone on again (asking for permission, if the app is on
  /// screen). Returns false if it still cannot start.
  Future<bool> retryMicrophone() async {
    try {
      await room.setMicrophone(true);
    } catch (_) {
      _setMicrophoneFailed(true);
      return false;
    }
    _muted = false;
    _setMicrophoneFailed(false);
    await _ui.setMuted(callUuid, false);
    return true;
  }

  void _setMicrophoneFailed(bool failed) {
    if (_microphoneFailed == failed || _microphoneController.isClosed) return;
    _microphoneFailed = failed;
    _microphoneController.add(failed);
  }

  /// Your camera, on or off. Video calls only: a voice call's token allows the microphone alone.
  Future<void> setCamera(bool on) => room.setCamera(on);

  /// Front or back camera.
  Future<void> switchCamera() => room.switchCamera();

  /// Loudspeaker on or off (earpiece, or the connected headset, when off).
  Future<void> setSpeakerOn(bool on) => room.setSpeakerOn(on);

  /// Audio outputs available now: earpiece, speaker, wired and bluetooth headsets.
  Future<List<lk.MediaDevice>> audioOutputs() => lk.Hardware.instance.audioOutputs();

  /// Routes the call's audio to one of [audioOutputs] (e.g. a bluetooth headset).
  /// Android only: on iOS the system picks the route (a connected headset wins)
  /// and people change it from CallKit's audio button or an AVRoutePickerView.
  Future<void> selectAudioOutput(lk.MediaDevice device) => lk.Hardware.instance.selectAudioOutput(device);

  /// Called by [PiShiftCalls] when the system UI changes the call.
  @internal
  Future<void> systemMuted(bool muted) async {
    _muted = muted;
    try {
      await room.setMicrophone(!muted);
      if (!muted) _setMicrophoneFailed(false);
    } catch (_) {
      if (!muted) _setMicrophoneFailed(true);
    }
  }

  /// The system UI (or a push) says the call is over.
  @internal
  Future<void> systemEnded(CallEnd end) => _finish(end);

  void _onRoomEvent(LiveEvent event) {
    switch (event) {
      case DataReceived(:final data, :final topic) when topic == callTopic:
        final message = _decode(data);
        if (message == null) return;
        final state = message['state'];
        if (message['event'] == 'accepted' && outgoing && _status == CallStatus.ringing) {
          unawaited(_ui.setConnected(callUuid));
          _setStatus(CallStatus.connected);
        }
        if (state is String && _finalStates.contains(state)) {
          final reason = message['reason'];
          unawaited(_finish(CallEnd(state, reason: reason is String ? reason : null)));
        }
      case MediaFailed(:final source) when source == 'microphone':
        _setMicrophoneFailed(true);
      case Disconnected(:final reason) when reason != LiveDisconnectReason.left:
        unawaited(
          _finish(
            CallEnd('ended', reason: reason == LiveDisconnectReason.roomClosed ? 'room_closed' : 'connection_lost'),
          ),
        );
      default:
        break;
    }
  }

  static Map<String, dynamic>? _decode(List<int> data) {
    try {
      final value = jsonDecode(utf8.decode(data));
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }

  /// Leaves the room and closes the native call, then completes [ended].
  Future<void> _finish(CallEnd end) async {
    if (_finishing) return;
    _finishing = true;
    _setStatus(CallStatus.ended);
    await _events?.cancel();
    _events = null;
    try {
      await room.leave();
    } finally {
      await _ui.end(callUuid);
      await _statusController.close();
      await _microphoneController.close();
      _ended.complete(end);
    }
  }

  void _setStatus(CallStatus status) {
    if (_status == status || _statusController.isClosed) return;
    _status = status;
    _statusController.add(status);
  }
}
