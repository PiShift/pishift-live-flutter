import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';

import 'models.dart';
import 'room.dart';

/// Data message topic the chat uses.
const chatTopic = 'pishift.chat';

/// One chat message.
@immutable
class LiveChatMessage {
  const LiveChatMessage({
    required this.id,
    required this.text,
    required this.fromIdentity,
    this.fromName = '',
    required this.sentAt,
    this.isLocal = false,
  });

  final String id;
  final String text;

  /// Who sent it, as LiveKit reports it (it cannot be faked by the sender).
  final String fromIdentity;
  final String fromName;
  final DateTime sentAt;

  /// You sent it.
  final bool isLocal;

  String get displayName => fromName.isEmpty ? fromIdentity : fromName;

  LiveChatMessage copyWith({String? text, String? fromName}) => LiveChatMessage(
    id: id,
    text: text ?? this.text,
    fromIdentity: fromIdentity,
    fromName: fromName ?? this.fromName,
    sentAt: sentAt,
    isLocal: isLocal,
  );

  @override
  String toString() => 'LiveChatMessage($fromIdentity: $text)';
}

/// Decides what to show for a message: return it as is, a changed copy (e.g.
/// with words masked), or null to hide it. Runs for your own messages too.
typedef LiveChatModerator = LiveChatMessage? Function(LiveChatMessage message);

/// Chat over the room's data messages: no server of your own needed.
///
/// ```dart
/// final chat = PiShiftChat(room, onMessage: (m) => banned(m.fromIdentity) ? null : m);
/// chat.messages.listen((all) => …);
/// await chat.send('Salam!');
/// ```
///
/// Sending needs the role's data permission (a live's viewers have it when
/// the live has chat on).
class PiShiftChat {
  PiShiftChat(this.room, {this.onMessage, this.maxMessages = 200, this.maxLength = 500, this.topic = chatTopic}) {
    _subscription = room.events.listen(_onEvent);
  }

  final PiShiftRoom room;
  final LiveChatModerator? onMessage;

  /// Older messages are dropped past this many.
  final int maxMessages;

  /// Longer messages are cut (sending) or ignored (receiving).
  final int maxLength;
  final String topic;

  final _messages = StreamController<List<LiveChatMessage>>.broadcast();
  final _incoming = StreamController<LiveChatMessage>.broadcast();
  final List<LiveChatMessage> _all = [];
  final Random _random = Random();
  late final StreamSubscription<LiveEvent> _subscription;

  /// Every message shown, oldest first.
  List<LiveChatMessage> get current => List.unmodifiable(_all);
  Stream<List<LiveChatMessage>> get messages => _messages.stream;

  /// Each new message as it is shown.
  Stream<LiveChatMessage> get received => _incoming.stream;

  /// Sends a message to everyone; it shows here at once. Empty text is ignored.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final body = trimmed.length > maxLength ? trimmed.substring(0, maxLength) : trimmed;
    final id = '${clock.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 32).toRadixString(36)}';

    await room.sendData(utf8.encode(jsonEncode({'type': 'chat', 'id': id, 'text': body})), topic: topic);

    final me = room.localParticipant;
    _add(
      LiveChatMessage(
        id: id,
        text: body,
        fromIdentity: me?.identity ?? '',
        fromName: me?.name ?? '',
        sentAt: clock.now(),
        isLocal: true,
      ),
    );
  }

  /// Hides a message already shown (e.g. after a report).
  void hide(String id) {
    final before = _all.length;
    _all.removeWhere((m) => m.id == id);
    if (_all.length != before) _publish();
  }

  Future<void> dispose() async {
    await _subscription.cancel();
    await _messages.close();
    await _incoming.close();
  }

  void _onEvent(LiveEvent event) {
    if (event is! DataReceived || event.topic != topic || event.fromIdentity == null) return;
    Object? message;
    try {
      message = jsonDecode(utf8.decode(event.data));
    } catch (_) {
      return;
    }
    if (message is! Map<String, Object?> || message['type'] != 'chat') return;
    final text = message['text'];
    if (text is! String || text.trim().isEmpty || text.length > maxLength) return;

    final from = event.fromIdentity!;
    final person = room.currentParticipants.where((p) => p.identity == from).firstOrNull;
    _add(
      LiveChatMessage(
        id: '${message['id'] ?? '$from-${clock.now().microsecondsSinceEpoch}'}',
        text: text.trim(),
        fromIdentity: from,
        fromName: person?.name ?? '',
        sentAt: clock.now(),
      ),
    );
  }

  void _add(LiveChatMessage message) {
    final shown = onMessage == null ? message : onMessage!(message);
    if (shown == null || _all.any((m) => m.id == shown.id)) return;
    _all.add(shown);
    if (_all.length > maxMessages) _all.removeRange(0, _all.length - maxMessages);
    if (!_incoming.isClosed) _incoming.add(shown);
    _publish();
  }

  void _publish() {
    if (!_messages.isClosed) _messages.add(current);
  }
}
