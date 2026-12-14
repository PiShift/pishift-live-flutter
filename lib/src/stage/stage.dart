import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../models.dart';
import '../room.dart';

/// Data message topic on which PiShift Live tells the room that the stage's
/// seats, locked seats or sources changed.
const stageTopic = 'pishift.stage';

/// Where someone stands with the stage.
enum StageStatus {
  /// In the audience: listening or watching.
  audience,

  /// Asked to come up; their seat is kept until they answer.
  invited,

  /// On stage: they may publish.
  onStage,
}

/// Someone's place on the stage, as everyone in the room sees it (the
/// participant attributes `stage`, `seat` and `hand` PiShift Live sets).
@immutable
class StageMember {
  const StageMember({
    required this.identity,
    this.name = '',
    this.role,
    this.isLocal = false,
    this.status = StageStatus.audience,
    this.seat,
    this.handRaisedAt,
  });

  /// Reads the stage attributes of a participant.
  factory StageMember.fromParticipant(LiveParticipant p) => StageMember(
    identity: p.identity,
    name: p.name,
    role: p.role,
    isLocal: p.isLocal,
    status: _status(p.attributes['stage']),
    seat: int.tryParse(p.attributes['seat'] ?? ''),
    handRaisedAt: DateTime.tryParse(p.attributes['hand'] ?? '')?.toUtc(),
  );

  /// Reads a member from the stage API (`StageMember` in the API reference).
  factory StageMember.fromJson(Map<String, Object?> json, {String name = '', String? role, bool isLocal = false}) =>
      StageMember(
        identity: '${json['identity']}',
        name: name,
        role: role,
        isLocal: isLocal,
        status: _status(json['status'] as String?),
        seat: (json['seat'] as num?)?.toInt(),
        handRaisedAt: DateTime.tryParse('${json['hand_raised_at'] ?? ''}')?.toUtc(),
      );

  final String identity;
  final String name;

  /// The role in the token (`host`, `viewer`, `listener`, …).
  final String? role;
  final bool isLocal;
  final StageStatus status;

  /// Their numbered seat (on stage, or kept for an invitation); null on an open stage.
  final int? seat;

  /// When their hand went up; null when it is down.
  final DateTime? handRaisedAt;

  bool get handRaised => handRaisedAt != null;
  bool get isOnStage => status == StageStatus.onStage;
  bool get isInvited => status == StageStatus.invited;
  String get displayName => name.isEmpty ? identity : name;

  StageMember _withPerson(LiveParticipant p) => StageMember(
    identity: identity,
    name: p.name,
    role: p.role,
    isLocal: p.isLocal,
    status: status,
    seat: seat,
    handRaisedAt: handRaisedAt,
  );

  static StageStatus _status(String? value) => switch (value) {
    'on_stage' => StageStatus.onStage,
    'invited' => StageStatus.invited,
    _ => StageStatus.audience,
  };

  @override
  bool operator ==(Object other) =>
      other is StageMember &&
      other.identity == identity &&
      other.name == name &&
      other.role == role &&
      other.isLocal == isLocal &&
      other.status == status &&
      other.seat == seat &&
      other.handRaisedAt == handRaisedAt;

  @override
  int get hashCode => Object.hash(identity, name, role, isLocal, status, seat, handRaisedAt);

  @override
  String toString() =>
      'StageMember($identity, ${status.name}${seat == null ? '' : ', seat $seat'}${handRaised ? ', hand' : ''})';
}

/// The room's stage as a plain value: who is up, who is invited, whose hand
/// is raised, and the seats.
@immutable
class StageState {
  const StageState({
    this.members = const [],
    this.seats,
    this.lockedSeats = const [],
    this.sources = const ['microphone', 'camera'],
  });

  /// Builds the stage from the room's participants and the stage settings.
  factory StageState.from(
    List<LiveParticipant> participants, {
    int? seats,
    List<int> lockedSeats = const [],
    List<String> sources = const ['microphone', 'camera'],
  }) => StageState(
    members: List.unmodifiable(participants.map(StageMember.fromParticipant)),
    seats: seats,
    lockedSeats: List.unmodifiable(lockedSeats),
    sources: List.unmodifiable(sources),
  );

  /// Everyone in the room, the local participant first.
  final List<StageMember> members;

  /// Numbered seats, or null for an open stage.
  final int? seats;
  final List<int> lockedSeats;

  /// What people on stage may publish (`microphone`, `camera`, `screen_share`).
  final List<String> sources;

  /// You.
  StageMember? get me => members.where((m) => m.isLocal).firstOrNull;

  /// On stage, by seat (then in room order).
  List<StageMember> get onStage => _bySeat(members.where((m) => m.isOnStage));

  /// Invited and not answered yet.
  List<StageMember> get invited => _bySeat(members.where((m) => m.isInvited));

  /// Raised hands, in the order they went up.
  List<StageMember> get hands {
    final raised = members.where((m) => m.handRaised).toList();
    raised.sort((a, b) => a.handRaisedAt!.compareTo(b.handRaisedAt!));
    return List.unmodifiable(raised);
  }

  bool get handRaised => me?.handRaised ?? false;
  bool get isInvited => me?.isInvited ?? false;
  bool get isOnStage => me?.isOnStage ?? false;
  int? get mySeat => me?.seat;

  bool isLocked(int seat) => lockedSeats.contains(seat);

  /// Who is on (or invited to) a seat.
  StageMember? atSeat(int seat) => members.where((m) => m.seat == seat && m.status != StageStatus.audience).firstOrNull;

  /// The lowest seat nobody holds and that is not locked.
  int? get firstFreeSeat {
    final total = seats;
    if (total == null) return null;
    for (var seat = 1; seat <= total; seat++) {
      if (!isLocked(seat) && atSeat(seat) == null) return seat;
    }
    return null;
  }

  StageState copyWith({
    List<StageMember>? members,
    int? Function()? seats,
    List<int>? lockedSeats,
    List<String>? sources,
  }) => StageState(
    members: members ?? this.members,
    seats: seats == null ? this.seats : seats(),
    lockedSeats: lockedSeats ?? this.lockedSeats,
    sources: sources ?? this.sources,
  );

  static List<StageMember> _bySeat(Iterable<StageMember> members) {
    final indexed = members.toList();
    final order = {for (var i = 0; i < indexed.length; i++) indexed[i].identity: i};
    indexed.sort((a, b) {
      final seat = (a.seat ?? 1 << 30).compareTo(b.seat ?? 1 << 30);
      return seat != 0 ? seat : order[a.identity]!.compareTo(order[b.identity]!);
    });
    return List.unmodifiable(indexed);
  }

  @override
  bool operator ==(Object other) =>
      other is StageState &&
      other.seats == seats &&
      _listEquals(other.members, members) &&
      _listEquals(other.lockedSeats, lockedSeats) &&
      _listEquals(other.sources, sources);

  @override
  int get hashCode => Object.hash(seats, Object.hashAll(members), Object.hashAll(lockedSeats), Object.hashAll(sources));
}

/// The stage refused something (e.g. `already_on_stage`, `no_invitation`,
/// `not_in_room`), or could not be reached.
class StageException implements Exception {
  const StageException(this.status, this.code, this.message);

  /// The HTTP status; 0 when there was no answer.
  final int status;
  final String code;
  final String message;

  @override
  String toString() => 'Stage: $code ($status) $message';
}

/// The stage of the room you are in: raise or lower your hand, answer an
/// invitation, step down, and follow everyone's place as streams.
///
/// ```dart
/// final stage = PiShiftStage(room: room, token: join.token);
/// stage.handRaised.listen((up) => …);
/// await stage.raiseHand();
/// ```
///
/// It calls PiShift Live's participant endpoints (`/api/v1/stage/…`) with your
/// participant token: only what you may do yourself. Bringing people up,
/// sending them back, inviting and locking seats are for your backend with its
/// API key; the UI kits take callbacks for those.
class PiShiftStage {
  PiShiftStage({required this.room, required String token, Uri? apiUrl, http.Client? client})
    : apiUrl = apiUrl ?? Uri.parse('https://api.live.pishift.co'),
      _token = token,
      _client = client ?? http.Client(),
      _ownsClient = client == null {
    _participants = room.currentParticipants;
    _state = _compute();
    _subscriptions
      ..add(room.participants.listen(_onParticipants))
      ..add(room.events.listen(_onEvent));
  }

  final PiShiftRoom room;

  /// The PiShift Live API.
  final Uri apiUrl;
  String _token;
  final http.Client _client;
  final bool _ownsClient;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  final _states = StreamController<StageState>.broadcast();

  List<LiveParticipant> _participants = const [];
  int? _seats;
  List<int> _lockedSeats = const [];
  List<String> _sources = const ['microphone', 'camera'];
  late StageState _state;

  /// What the API answered for you, until the room's attributes catch up.
  StageMember? _answered;
  StageMember? _answeredOver;

  /// The stage as it is now.
  StageState get current => _state;

  /// The stage on every change.
  Stream<StageState> get states => _states.stream;

  /// Whether your hand is raised.
  Stream<bool> get handRaised => states.map((s) => s.handRaised).distinct();

  /// Your pending invitation (with the seat kept for you), or null.
  Stream<StageMember?> get invitation => states.map((s) => s.isInvited ? s.me : null).distinct();

  /// Whether you are on stage.
  Stream<bool> get onStage => states.map((s) => s.isOnStage).distinct();

  /// Your seat, when you have one.
  Stream<int?> get seat => states.map((s) => s.mySeat).distinct();

  /// Raised hands, in the order they went up (for hosts).
  Stream<List<StageMember>> get hands => states.map((s) => s.hands).distinct(_listEquals);

  /// Use a renewed participant token from now on.
  set token(String token) => _token = token;

  /// Fetches the stage's seats, locked seats and sources (they change rarely
  /// and arrive as a data message when they do; call this once after joining).
  Future<StageState> refresh() async {
    final body = await _send('GET', '');
    final data = body['data'];
    if (data is Map<String, Object?>) {
      _applySettings(data);
      _update();
    }
    return _state;
  }

  /// Asks to come on stage. Raising it again keeps its place in the queue.
  Future<StageMember> raiseHand() => _act('POST', '/hand');

  Future<StageMember> lowerHand() => _act('DELETE', '/hand');

  /// Comes on stage in the seat kept for you.
  Future<StageMember> acceptInvitation() => _act('POST', '/invitation/accept');

  Future<StageMember> refuseInvitation() => _act('POST', '/invitation/refuse');

  /// Steps down to the audience (you stop publishing).
  Future<StageMember> leaveStage() => _act('POST', '/leave');

  Future<void> dispose() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    await _states.close();
    if (_ownsClient) _client.close();
  }

  Future<StageMember> _act(String method, String path) async {
    final body = await _send(method, path);
    final data = body['data'];
    if (data is! Map<String, Object?>) throw const StageException(0, 'invalid_response', 'The stage answered nothing.');

    final person = _participants.where((p) => p.isLocal).firstOrNull;
    final member = StageMember.fromJson(data, name: person?.name ?? '', role: person?.role, isLocal: true);
    _answered = member;
    _answeredOver = _derivedMe();
    _update();
    return member;
  }

  Future<Map<String, Object?>> _send(String method, String path) async {
    final request = http.Request(method, apiUrl.resolve('/api/v1/stage$path'))
      ..headers.addAll({'Authorization': 'Bearer $_token', 'Accept': 'application/json'});

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request)).timeout(const Duration(seconds: 10));
    } catch (e) {
      throw StageException(0, 'unreachable', '$e');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }
    final json = decoded is Map<String, Object?> ? decoded : const <String, Object?>{};
    if (response.statusCode >= 200 && response.statusCode < 300) return json;

    final error = json['error'];
    final code = error is Map ? '${error['code']}' : 'http_${response.statusCode}';
    final message = error is Map ? '${error['message']}' : response.reasonPhrase ?? '';
    throw StageException(response.statusCode, code, message);
  }

  void _onParticipants(List<LiveParticipant> people) {
    _participants = people;
    _update();
  }

  void _onEvent(LiveEvent event) {
    if (event is! DataReceived || event.topic != stageTopic) return;
    try {
      final message = jsonDecode(utf8.decode(event.data));
      if (message is Map<String, Object?> && message['type'] == 'stage') {
        _applySettings(message);
        _update();
      }
    } catch (_) {
      // Not a stage message we understand.
    }
  }

  void _applySettings(Map<String, Object?> data) {
    if (data.containsKey('seats')) _seats = (data['seats'] as num?)?.toInt();
    final locked = data['locked_seats'];
    if (locked is List) _lockedSeats = [for (final s in locked) (s as num).toInt()];
    final sources = data['sources'];
    if (sources is List) _sources = [for (final s in sources) '$s'];
  }

  StageMember? _derivedMe() {
    final me = _participants.where((p) => p.isLocal).firstOrNull;
    return me == null ? null : StageMember.fromParticipant(me);
  }

  StageState _compute() {
    final base = StageState.from(_participants, seats: _seats, lockedSeats: _lockedSeats, sources: _sources);
    final answered = _answered;
    if (answered == null) return base;

    // The room's attributes moved on since the answer: they are the truth now.
    final derived = _derivedMe();
    if (derived != _answeredOver || derived == null) {
      _answered = null;
      _answeredOver = null;
      return base;
    }
    final person = _participants.firstWhere((p) => p.isLocal);
    return base.copyWith(members: [for (final m in base.members) m.isLocal ? answered._withPerson(person) : m]);
  }

  void _update() {
    final next = _compute();
    if (next == _state) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
