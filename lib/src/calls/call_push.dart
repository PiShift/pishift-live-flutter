import 'dart:convert';

import 'package:meta/meta.dart';

/// What a PiShift Live call push says, from an FCM data message (Android) or an
/// APNs VoIP / background push (iOS).
///
/// Your backend gets the push ready-made in the `call.ringing`,
/// `call.accepted`, `call.cancelled` and `call.missed` webhooks and sends it to
/// the callees' devices; [CallPush.parse] reads it back on the phone.
@immutable
class CallPush {
  const CallPush({
    required this.event,
    required this.callId,
    required this.callUuid,
    required this.seq,
    required this.caller,
    required this.callerName,
    required this.video,
    required this.answeredBy,
    required this.ringExpiresAt,
  });

  /// `ringing` to show the incoming call; `accepted`, `cancelled` or `missed` to stop ringing.
  final String event;
  final String callId;

  /// The call as a UUID, for CallKit and Android's call screen.
  final String callUuid;
  final int seq;
  final String caller;
  final String callerName;
  final bool video;

  /// Who answered, on `accepted`.
  final String? answeredBy;
  final DateTime ringExpiresAt;

  bool get isRinging => event == 'ringing';

  /// Accepted (here or elsewhere), cancelled by the caller, or missed: the phone stops ringing.
  bool get stopsRinging => event == 'accepted' || event == 'cancelled' || event == 'missed';

  /// How long the phone should still ring, never negative.
  Duration ringsFor([DateTime? now]) {
    final left = ringExpiresAt.difference(now ?? DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Reads a push message. Accepts the FCM `data` map, the APNs payload (with
  /// its `pishift` key), or either as received by a plugin (values may be
  /// JSON strings). Returns null for anything that is not a PiShift Live call push.
  static CallPush? parse(Map<dynamic, dynamic> message) {
    Map<dynamic, dynamic> data = message;
    final nested = message['pishift'];
    if (nested is Map) {
      data = nested;
    } else if (nested is String) {
      try {
        final decoded = jsonDecode(nested);
        if (decoded is Map) data = decoded;
      } on FormatException {
        return null;
      }
    }

    String? str(String key) {
      final value = data[key];
      return value == null ? null : '$value';
    }

    if (str('type') != 'pishift.call') return null;
    final event = str('event');
    final callId = str('call_id');
    final callUuid = str('call_uuid');
    final expires = DateTime.tryParse(str('ring_expires_at') ?? '');
    if (event == null || callId == null || callUuid == null || expires == null) return null;

    final answeredBy = str('answered_by');

    return CallPush(
      event: event,
      callId: callId,
      callUuid: callUuid,
      seq: int.tryParse(str('seq') ?? '') ?? 0,
      caller: str('caller') ?? '',
      callerName: str('caller_name') ?? str('caller') ?? '',
      video: str('video') == '1' || str('video') == 'true',
      answeredBy: answeredBy == null || answeredBy.isEmpty ? null : answeredBy,
      ringExpiresAt: expires,
    );
  }

  /// The push as the flat string map it arrived as (kept with the native call).
  Map<String, String> toData() => {
    'type': 'pishift.call',
    'event': event,
    'call_id': callId,
    'call_uuid': callUuid,
    'seq': '$seq',
    'caller': caller,
    'caller_name': callerName,
    'video': video ? '1' : '0',
    'answered_by': answeredBy ?? '',
    'ring_expires_at': ringExpiresAt.toUtc().toIso8601String(),
  };
}
