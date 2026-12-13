import 'package:flutter/widgets.dart';

import '../call.dart';

/// Every word the call screens show. English and Arabic come built in; pass
/// your own (or `copyWith` one) for other languages or wording.
@immutable
class PiShiftCallTexts {
  const PiShiftCallTexts({
    this.calling = 'Calling…',
    this.connecting = 'Connecting…',
    this.reconnecting = 'Reconnecting…',
    this.mute = 'Mute',
    this.unmute = 'Unmute',
    this.speaker = 'Speaker',
    this.cameraOn = 'Turn camera on',
    this.cameraOff = 'Turn camera off',
    this.switchCamera = 'Switch camera',
    this.endCall = 'End call',
    this.cancelCall = 'Cancel',
    this.you = 'You',
    this.ended = 'Call ended',
    this.declined = 'Declined',
    this.busy = 'Busy',
    this.noAnswer = 'No answer',
    this.cancelled = 'Call cancelled',
    this.failed = 'Call failed',
    this.connectionLost = 'Connection lost',
    this.cameraOffLabel = 'Camera off',
    this.microphoneOff = 'Your microphone is off. Tap to turn it on.',
  });

  /// Arabic.
  static const arabic = PiShiftCallTexts(
    calling: 'جارٍ الاتصال…',
    connecting: 'جارٍ الاتصال بالمكالمة…',
    reconnecting: 'جارٍ إعادة الاتصال…',
    mute: 'كتم الصوت',
    unmute: 'إلغاء الكتم',
    speaker: 'مكبّر الصوت',
    cameraOn: 'تشغيل الكاميرا',
    cameraOff: 'إيقاف الكاميرا',
    switchCamera: 'تبديل الكاميرا',
    endCall: 'إنهاء المكالمة',
    cancelCall: 'إلغاء',
    you: 'أنت',
    ended: 'انتهت المكالمة',
    declined: 'تم الرفض',
    busy: 'مشغول',
    noAnswer: 'لا يوجد رد',
    cancelled: 'أُلغيت المكالمة',
    failed: 'تعذّرت المكالمة',
    connectionLost: 'انقطع الاتصال',
    cameraOffLabel: 'الكاميرا متوقفة',
    microphoneOff: 'الميكروفون متوقف. اضغط لتشغيله.',
  );

  /// The built-in texts for [locale]: Arabic for `ar`, English otherwise.
  static PiShiftCallTexts forLocale(Locale? locale) => locale?.languageCode == 'ar' ? arabic : const PiShiftCallTexts();

  final String calling;
  final String connecting;
  final String reconnecting;
  final String mute;
  final String unmute;
  final String speaker;
  final String cameraOn;
  final String cameraOff;
  final String switchCamera;
  final String endCall;
  final String cancelCall;
  final String you;
  final String ended;
  final String declined;
  final String busy;
  final String noAnswer;
  final String cancelled;
  final String failed;
  final String connectionLost;
  final String cameraOffLabel;

  /// Shown when the microphone could not start (e.g. no permission yet).
  final String microphoneOff;

  /// What to say about how a call ended.
  String endedText(CallEnd end) {
    if (end.reason == 'connection_lost' || end.reason == 'join_failed') {
      return end.reason == 'join_failed' ? failed : connectionLost;
    }
    return switch (end.state) {
      'declined' => declined,
      'busy' => busy,
      'missed' => noAnswer,
      'cancelled' => cancelled,
      'failed' => failed,
      _ => ended,
    };
  }

  /// A call's length: `4:05`, or `1:02:09` past an hour.
  static String duration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  PiShiftCallTexts copyWith({
    String? calling,
    String? connecting,
    String? reconnecting,
    String? mute,
    String? unmute,
    String? speaker,
    String? cameraOn,
    String? cameraOff,
    String? switchCamera,
    String? endCall,
    String? cancelCall,
    String? you,
    String? ended,
    String? declined,
    String? busy,
    String? noAnswer,
    String? cancelled,
    String? failed,
    String? connectionLost,
    String? cameraOffLabel,
    String? microphoneOff,
  }) => PiShiftCallTexts(
    calling: calling ?? this.calling,
    connecting: connecting ?? this.connecting,
    reconnecting: reconnecting ?? this.reconnecting,
    mute: mute ?? this.mute,
    unmute: unmute ?? this.unmute,
    speaker: speaker ?? this.speaker,
    cameraOn: cameraOn ?? this.cameraOn,
    cameraOff: cameraOff ?? this.cameraOff,
    switchCamera: switchCamera ?? this.switchCamera,
    endCall: endCall ?? this.endCall,
    cancelCall: cancelCall ?? this.cancelCall,
    you: you ?? this.you,
    ended: ended ?? this.ended,
    declined: declined ?? this.declined,
    busy: busy ?? this.busy,
    noAnswer: noAnswer ?? this.noAnswer,
    cancelled: cancelled ?? this.cancelled,
    failed: failed ?? this.failed,
    connectionLost: connectionLost ?? this.connectionLost,
    cameraOffLabel: cameraOffLabel ?? this.cameraOffLabel,
    microphoneOff: microphoneOff ?? this.microphoneOff,
  );
}
