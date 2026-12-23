import 'package:meta/meta.dart';

/// Text stream topic voice agents write captions to.
const captionTopic = 'lk.transcription';

/// What someone said in a conversation with a voice agent: the agent, or a
/// person as the agent understood them.
@immutable
class LiveCaption {
  const LiveCaption({
    required this.id,
    required this.identity,
    required this.text,
    this.isLocal = false,
    this.isFinal = false,
  });

  /// Stays the same while the text grows.
  final String id;

  /// Who said it.
  final String identity;
  final String text;

  /// You said it.
  final bool isLocal;

  /// The text will not change any more.
  final bool isFinal;

  @override
  bool operator ==(Object other) =>
      other is LiveCaption &&
      other.id == id &&
      other.identity == identity &&
      other.text == text &&
      other.isLocal == isLocal &&
      other.isFinal == isFinal;

  @override
  int get hashCode => Object.hash(id, identity, text, isLocal, isFinal);

  @override
  String toString() => 'LiveCaption($identity: $text${isFinal ? '' : '…'})';
}

/// Puts captions together from the pieces agents send. An agent's words come
/// as one stream that grows; a person's are sent again in full, in a new
/// stream for the same segment, each time the agent hears more.
class CaptionLog {
  CaptionLog({this.maxCaptions = 200});

  /// Older captions are dropped past this many.
  final int maxCaptions;

  final List<LiveCaption> _captions = [];
  final Map<String, String> _streams = {};

  /// Oldest first.
  List<LiveCaption> get captions => List.unmodifiable(_captions);

  void add({
    required String segment,
    required String stream,
    required String identity,
    required String text,
    bool isLocal = false,
  }) {
    if (text.isEmpty) return;
    final index = _indexOf(segment, identity);
    final grows = index >= 0 && _streams[_key(segment, identity)] == stream;
    _streams[_key(segment, identity)] = stream;

    final caption = LiveCaption(
      id: segment,
      identity: identity,
      text: grows ? _captions[index].text + text : text,
      isLocal: isLocal,
    );
    if (index >= 0) {
      _captions[index] = caption;
      return;
    }
    _captions.add(caption);
    if (_captions.length > maxCaptions) {
      final dropped = _captions.removeAt(0);
      _streams.remove(_key(dropped.id, dropped.identity));
    }
  }

  /// The segment is complete. Returns whether that changed anything.
  bool finish(String segment, String identity) {
    final index = _indexOf(segment, identity);
    _streams.remove(_key(segment, identity));
    if (index < 0 || _captions[index].isFinal) return false;
    final c = _captions[index];
    _captions[index] = LiveCaption(id: c.id, identity: c.identity, text: c.text, isLocal: c.isLocal, isFinal: true);
    return true;
  }

  void clear() {
    _captions.clear();
    _streams.clear();
  }

  int _indexOf(String segment, String identity) =>
      _captions.lastIndexWhere((c) => c.id == segment && c.identity == identity);

  static String _key(String segment, String identity) => '$segment\n$identity';
}
