import 'dart:async';

import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:meta/meta.dart';

import 'call_push.dart';

/// How the native incoming-call screen looks. Pass the same values wherever
/// you show calls (your app and its background push handler).
@immutable
class IncomingCallStyle {
  const IncomingCallStyle({
    this.appName = 'PiShift Live',
    this.acceptText = 'Accept',
    this.declineText = 'Decline',
    this.missedCallText = 'Missed call',
    this.iosIconName,
    this.androidRingtone = 'system_ringtone_default',
    this.androidBackgroundColor = '#0F172A',
    this.androidAccentColor = '#22C55E',
  });

  final String appName;
  final String acceptText;
  final String declineText;

  /// The missed-call notification's title (Android).
  final String missedCallText;

  /// An image in the iOS app's asset catalog shown in CallKit (template, 40×40 pt).
  final String? iosIconName;
  final String androidRingtone;
  final String androidBackgroundColor;
  final String androidAccentColor;
}

/// What the person did on the native call screen.
sealed class NativeCallAction {
  const NativeCallAction(this.callUuid);
  final String callUuid;
}

/// Tapped Accept. [push] is the push that rang, when known.
class NativeCallAccepted extends NativeCallAction {
  const NativeCallAccepted(super.callUuid, this.push);
  final CallPush? push;
}

class NativeCallDeclined extends NativeCallAction {
  const NativeCallDeclined(super.callUuid, this.push);
  final CallPush? push;
}

/// Hung up from the system UI (CallKit's end button, the notification, a headset).
class NativeCallEnded extends NativeCallAction {
  const NativeCallEnded(super.callUuid);
}

/// Rang until the native timeout without an answer.
class NativeCallTimedOut extends NativeCallAction {
  const NativeCallTimedOut(super.callUuid);
}

class NativeCallMuteToggled extends NativeCallAction {
  const NativeCallMuteToggled(super.callUuid, this.muted);
  final bool muted;
}

/// The iOS PushKit token changed: send the new one to your backend.
class VoipTokenUpdated extends NativeCallAction {
  const VoipTokenUpdated() : super('');
}

/// A native call the system knows about.
@immutable
class NativeCall {
  const NativeCall({required this.callUuid, required this.accepted, this.push});
  final String callUuid;
  final bool accepted;
  final CallPush? push;
}

/// The system's call UI: CallKit on iOS, the full-screen incoming-call
/// notification on Android. [PluginCallUi] is the real one; tests use fakes.
abstract interface class NativeCallUi {
  Stream<NativeCallAction> get actions;
  Future<void> showIncoming(CallPush push, IncomingCallStyle style);

  /// Reports a call this device started (CallKit then manages its audio).
  Future<void> startOutgoing({required String callUuid, required String calleeName, required bool video});
  Future<void> setConnected(String callUuid);
  Future<void> end(String callUuid);
  Future<void> setMuted(String callUuid, bool muted);
  Future<List<NativeCall>> activeCalls();

  /// The iOS PushKit (VoIP) token, or null on Android.
  Future<String?> voipToken();
}

/// [NativeCallUi] over the flutter_callkit_incoming plugin.
class PluginCallUi implements NativeCallUi {
  const PluginCallUi();

  static const _pushKey = 'pishift_push';

  @override
  Stream<NativeCallAction> get actions => FlutterCallkitIncoming.onEvent.transform(
    StreamTransformer.fromHandlers(
      handleData: (event, sink) {
        final action = _action(event);
        if (action != null) sink.add(action);
      },
    ),
  );

  static NativeCallAction? _action(CallEvent? event) => switch (event) {
    CallEventActionCallAccept(:final callKitParams) => NativeCallAccepted(_id(callKitParams.id), _push(callKitParams)),
    CallEventActionCallDecline(:final callKitParams) => NativeCallDeclined(_id(callKitParams.id), _push(callKitParams)),
    CallEventActionCallEnded(:final callKitParams) => NativeCallEnded(_id(callKitParams.id)),
    CallEventActionCallTimeout(:final id) => NativeCallTimedOut(_id(id)),
    CallEventActionCallToggleMute(:final id, :final isMuted) => NativeCallMuteToggled(_id(id), isMuted),
    CallEventActionDidUpdateDevicePushTokenVoip() => const VoipTokenUpdated(),
    _ => null,
  };

  /// PiShift Live sends UUIDs in lower case; native code may hand them back in upper case.
  static String _id(String? id) => (id ?? '').toLowerCase();

  static CallPush? _push(CallKitParams params) {
    final extra = params.extra;
    final stored = extra?[_pushKey];
    if (stored is Map) return CallPush.parse(stored);
    // A call shown by the iOS PushKit handler carries the push itself in extra.
    return extra == null ? null : CallPush.parse(extra);
  }

  @override
  Future<void> showIncoming(CallPush push, IncomingCallStyle style) {
    return FlutterCallkitIncoming.showCallkitIncoming(
      CallKitParams(
        id: push.callUuid,
        nameCaller: push.callerName,
        appName: style.appName,
        handle: push.caller,
        type: push.video ? 1 : 0,
        duration: push.ringsFor().inMilliseconds,
        missedCallNotification: NotificationParams(
          showNotification: true,
          isShowCallback: false,
          subtitle: style.missedCallText,
        ),
        extra: {_pushKey: push.toData()},
        android: AndroidParams(
          isCustomNotification: true,
          isShowLogo: false,
          ringtonePath: style.androidRingtone,
          backgroundColor: style.androidBackgroundColor,
          actionColor: style.androidAccentColor,
          textColor: '#ffffff',
          isShowFullLockedScreen: true,
          isImportant: true,
          incomingCallNotificationChannelName: 'Incoming calls',
          missedCallNotificationChannelName: 'Missed calls',
          isFullScreen: true,
          textAccept: style.acceptText,
          textDecline: style.declineText,
        ),
        ios: IOSParams(
          iconName: style.iosIconName,
          handleType: 'generic',
          supportsVideo: push.video,
          maximumCallGroups: 1,
          maximumCallsPerCallGroup: 1,
          supportsDTMF: false,
          supportsHolding: false,
          supportsGrouping: false,
          supportsUngrouping: false,
          includesCallsInRecents: true,
          configureAudioSession: true,
          audioSessionMode: push.video ? 'videoChat' : 'voiceChat',
          audioSessionActive: true,
        ),
      ),
    );
  }

  @override
  Future<void> startOutgoing({required String callUuid, required String calleeName, required bool video}) {
    return FlutterCallkitIncoming.startCall(
      CallKitParams(
        id: callUuid,
        nameCaller: calleeName,
        handle: calleeName,
        type: video ? 1 : 0,
        ios: IOSParams(
          handleType: 'generic',
          supportsVideo: video,
          configureAudioSession: true,
          audioSessionMode: video ? 'videoChat' : 'voiceChat',
        ),
        android: const AndroidParams(isCustomNotification: true),
      ),
    );
  }

  @override
  Future<void> setConnected(String callUuid) => FlutterCallkitIncoming.setCallConnected(callUuid);

  @override
  Future<void> end(String callUuid) => FlutterCallkitIncoming.endCall(callUuid);

  @override
  Future<void> setMuted(String callUuid, bool muted) => FlutterCallkitIncoming.muteCall(callUuid, isMuted: muted);

  @override
  Future<List<NativeCall>> activeCalls() async {
    final calls = await FlutterCallkitIncoming.activeCalls();
    return [for (final c in calls) NativeCall(callUuid: _id(c.id), accepted: c.isAccepted, push: _push(c))];
  }

  @override
  Future<String?> voipToken() async {
    final token = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
    return token == null || token.isEmpty ? null : token;
  }
}
