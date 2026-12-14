import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../models.dart';
import '../../room.dart';
import '../kit_theme.dart';
import '../kit_widgets.dart';
import 'meeting_texts.dart';

/// Someone waiting in the meeting's lobby. People in the lobby are hidden in
/// the room, so the host's app learns about them from your backend (the
/// `meeting.participant_waiting` webhook, or
/// `GET /api/v1/meetings/{id}/participants?status=waiting`).
@immutable
class MeetingGuest {
  const MeetingGuest({required this.identity, this.name = ''});

  final String identity;
  final String name;

  String get displayName => name.isEmpty ? identity : name;

  @override
  bool operator ==(Object other) => other is MeetingGuest && other.identity == identity && other.name == name;

  @override
  int get hashCode => Object.hash(identity, name);
}

/// The host's buttons in the meeting kit, each wired to your backend (which
/// holds the API key; the app never does). Throw to report a failure.
///
/// * [onAdmit] / [onDeny]: `POST /api/v1/meetings/{id}/participants/{identity}/admit` (`/deny`)
/// * [onMute]: `POST /api/v1/meetings/{id}/participants/{identity}/mute`
/// * [onRemove]: `DELETE /api/v1/meetings/{id}/participants/{identity}`
/// * [onMuteAll]: `POST /api/v1/meetings/{id}/mute-all`
/// * [onEnd]: `POST /api/v1/meetings/{id}/end`
///
/// A button whose callback is null is not shown.
@immutable
class PiShiftMeetingHostActions {
  const PiShiftMeetingHostActions({this.onAdmit, this.onDeny, this.onMute, this.onRemove, this.onMuteAll, this.onEnd});

  final Future<void> Function(String identity)? onAdmit;
  final Future<void> Function(String identity)? onDeny;
  final Future<void> Function(String identity)? onMute;
  final Future<void> Function(String identity)? onRemove;
  final Future<void> Function()? onMuteAll;
  final Future<void> Function()? onEnd;
}

/// How the meeting's videos are laid out.
enum MeetingLayout {
  /// Everyone in equal tiles.
  grid,

  /// Whoever talks large, the others in a strip.
  speaker,
}

/// A complete meeting screen for a [PiShiftRoom] joined with a meeting's
/// `join` (`POST /api/v1/meetings/{id}/join` on your backend). Show
/// [PiShiftMeetingPreJoin] first to pick the camera, microphone and name.
///
/// * Role `waiting`: a lobby screen until the host admits you. Admission
///   arrives without reconnecting; your camera and microphone then turn on
///   as chosen ([startCamera], [startMicrophone]).
/// * In the meeting: grid or speaker layout, a shared screen full view,
///   microphone, camera, flip and screen share (when your role may share).
/// * The participants panel lists who is in, and for the host who waits in
///   the lobby ([waiting]), with admit, deny, mute, remove and mute
///   everyone ([hostActions]).
/// * When the host mutes you, a notice says so.
///
/// Colours follow [PiShiftKitTheme], words [texts] (else the locale, Arabic
/// built in); the layout mirrors in right-to-left languages.
class PiShiftMeetingScreen extends StatefulWidget {
  const PiShiftMeetingScreen({
    super.key,
    required this.room,
    this.title,
    this.hostActions = const PiShiftMeetingHostActions(),
    this.waiting,
    this.initialWaiting = const [],
    this.isHost,
    this.startMicrophone = true,
    this.startCamera = true,
    this.layout = MeetingLayout.grid,
    this.onLeave,
    this.theme,
    this.texts,
    this.avatarBuilder,
  });

  final PiShiftRoom room;
  final String? title;
  final PiShiftMeetingHostActions hostActions;

  /// For the host: who waits in the lobby, from your backend.
  final Stream<List<MeetingGuest>>? waiting;
  final List<MeetingGuest> initialWaiting;

  /// Whether you are the host; by default, when your role is `host`.
  final bool? isHost;

  /// Turn the microphone / camera on once admitted from the lobby.
  final bool startMicrophone;
  final bool startCamera;

  /// The layout to start with; people can switch.
  final MeetingLayout layout;

  /// Called after you leave (or end the meeting), and from the "Close"
  /// button once it is over, e.g. `Navigator.of(context).pop`.
  final VoidCallback? onLeave;
  final PiShiftKitTheme? theme;
  final PiShiftMeetingTexts? texts;
  final KitAvatarBuilder? avatarBuilder;

  @override
  State<PiShiftMeetingScreen> createState() => _PiShiftMeetingScreenState();
}

class _PiShiftMeetingScreenState extends State<PiShiftMeetingScreen> with KitRoomWatcher<PiShiftMeetingScreen> {
  late MeetingLayout _layout = widget.layout;
  late final ValueNotifier<List<MeetingGuest>> _waiting = ValueNotifier(widget.initialWaiting);
  late final ValueNotifier<List<LiveParticipant>> _people = ValueNotifier(const []);
  StreamSubscription<List<MeetingGuest>>? _waitingSubscription;
  bool _left = false;
  String? _lastRole;
  bool _mutedByHost = false;
  DateTime? _myMicrophoneChange;
  String? _lastSpeaker;

  @override
  PiShiftRoom get watchedRoom => widget.room;

  bool get _isHost => widget.isHost ?? me?.role == 'host';
  bool get _inLobby => me?.role == 'waiting';

  PiShiftMeetingTexts get _texts => widget.texts ?? PiShiftMeetingTexts.forLocale(Localizations.maybeLocaleOf(context));

  @override
  void initState() {
    super.initState();
    watchRoom();
    _people.value = people;
    _lastRole = me?.role;
    _waitingSubscription = widget.waiting?.listen((guests) => _waiting.value = guests);
  }

  @override
  void didUpdateWidget(PiShiftMeetingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.room, widget.room)) {
      unwatchRoom();
      endedReason = null;
      watchRoom();
    }
    if (oldWidget.waiting != widget.waiting) {
      _waitingSubscription?.cancel();
      _waitingSubscription = widget.waiting?.listen((guests) => _waiting.value = guests);
    }
  }

  @override
  void dispose() {
    unwatchRoom();
    _waitingSubscription?.cancel();
    _waiting.dispose();
    _people.dispose();
    super.dispose();
  }

  @override
  void onParticipants(List<LiveParticipant> previous, List<LiveParticipant> next) {
    _people.value = next;
    final before = previous.where((p) => p.isLocal).firstOrNull;
    final now = next.where((p) => p.isLocal).firstOrNull;
    if (now == null) return;
    _lastRole = now.role;

    // Admitted from the lobby: allowed to publish now, so turn on what was chosen.
    final admitted =
        now.role != 'waiting' && now.canPublish && (before == null || !before.canPublish || before.role == 'waiting');
    if (admitted && before != null) {
      runAction(() async {
        if (widget.startMicrophone && now.mayPublish('microphone')) await _setMicrophone(true);
        if (widget.startCamera && now.mayPublish('camera')) await widget.room.setCamera(true);
      }, _texts.actionFailed);
    }

    // The microphone went off without us: the host (or mute everyone) did it.
    if (before != null && before.microphoneEnabled && !now.microphoneEnabled) {
      final ours =
          _myMicrophoneChange != null && clock.now().difference(_myMicrophoneChange!) < const Duration(seconds: 3);
      if (!ours) setState(() => _mutedByHost = true);
    }
    if (now.microphoneEnabled && _mutedByHost) setState(() => _mutedByHost = false);

    final speaking =
        next.where((p) => p.isSpeaking && !p.isLocal).firstOrNull ?? next.where((p) => p.isSpeaking).firstOrNull;
    if (speaking != null) _lastSpeaker = speaking.identity;
  }

  Future<void> _setMicrophone(bool on) async {
    _myMicrophoneChange = clock.now();
    await widget.room.setMicrophone(on);
    if (on && mounted) setState(() => _mutedByHost = false);
  }

  Future<void> _leave() async {
    _left = true;
    await runAction(widget.room.leave, _texts.actionFailed);
    widget.onLeave?.call();
  }

  Future<void> _askLeave(ResolvedKitTheme theme, PiShiftMeetingTexts texts) async {
    final end = widget.hostActions.onEnd;
    if (!_isHost || end == null) return _leave();
    final direction = Directionality.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: direction,
        child: AlertDialog(
          backgroundColor: theme.surfaceColor,
          content: Text(texts.endQuestion, style: theme.bodyStyle),
          actions: [
            KitTextButton(label: texts.cancel, onPressed: () => Navigator.of(context).pop(), theme: theme),
            KitTextButton(label: texts.leave, onPressed: () => Navigator.of(context).pop('leave'), theme: theme),
            KitTextButton(
              label: texts.endForAll,
              onPressed: () => Navigator.of(context).pop('end'),
              theme: theme,
              filled: true,
              danger: true,
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'end') await runAction(end, texts.actionFailed);
    await _leave();
  }

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftKitTheme.of(context, widget.theme);
    final texts = _texts;
    final avatar =
        widget.avatarBuilder ?? ((context, name, size) => KitAvatar(name: name, size: size, color: theme.avatarColor));

    final ended = endedReason;
    if (ended != null) {
      final text = switch (ended) {
        LiveDisconnectReason.left => _left ? texts.left : texts.meetingEnded,
        LiveDisconnectReason.removed => _lastRole == 'waiting' ? texts.denied : texts.removed,
        LiveDisconnectReason.connectionLost => texts.connectionLost,
        _ => texts.meetingEnded,
      };
      return KitScaffold(
        theme: theme,
        child: KitEndedView(text: text, closeLabel: texts.close, theme: theme, onClose: widget.onLeave),
      );
    }

    if (_inLobby) return KitScaffold(theme: theme, child: _lobby(theme, texts, avatar));

    return KitScaffold(
      theme: theme,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(theme, texts, avatar),
            if (_mutedByHost)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: KitBanner(
                  text: texts.mutedByHost,
                  theme: theme,
                  icon: Icons.mic_off,
                  onTap: () => runAction(() => _setMicrophone(true), texts.actionFailed),
                ),
              ),
            if (notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: KitBanner(text: notice!, theme: theme, icon: Icons.error_outline, color: theme.dangerColor),
              ),
            Expanded(child: _stage(theme, texts, avatar)),
            KitControlBar(children: _controls(theme, texts)),
          ],
        ),
      ),
    );
  }

  Widget _lobby(ResolvedKitTheme theme, PiShiftMeetingTexts texts, KitAvatarBuilder avatar) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            avatar(context, me?.displayName ?? '?', 88),
            const SizedBox(height: 20),
            if (widget.title != null) ...[
              Text(widget.title!, style: theme.mutedStyle, textAlign: TextAlign.center),
              const SizedBox(height: 8),
            ],
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(texts.lobbyTitle, style: theme.titleStyle, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            Text(texts.lobbyBody, style: theme.mutedStyle, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            SizedBox.square(dimension: 28, child: CircularProgressIndicator(color: theme.accentColor, strokeWidth: 3)),
            const SizedBox(height: 24),
            KitTextButton(label: texts.leave, onPressed: _leave, theme: theme, danger: true),
          ],
        ),
      ),
    ),
  );

  Widget _header(ResolvedKitTheme theme, PiShiftMeetingTexts texts, KitAvatarBuilder avatar) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.title != null)
                Text(widget.title!, style: theme.labelStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (connection == LiveConnectionState.reconnecting)
                KitPill(text: texts.reconnecting, color: const Color(0xFFB45309)),
            ],
          ),
        ),
        IconButton(
          tooltip: _layout == MeetingLayout.grid ? texts.speakerView : texts.gridView,
          onPressed: () =>
              setState(() => _layout = _layout == MeetingLayout.grid ? MeetingLayout.speaker : MeetingLayout.grid),
          icon: Icon(
            _layout == MeetingLayout.grid ? Icons.person_outline : Icons.grid_view,
            color: theme.foregroundColor,
          ),
        ),
        ValueListenableBuilder<List<MeetingGuest>>(
          valueListenable: _waiting,
          builder: (context, waiting, _) => Badge(
            isLabelVisible: _isHost && waiting.isNotEmpty,
            label: Text('${waiting.length}'),
            backgroundColor: theme.dangerColor,
            child: IconButton(
              tooltip: _isHost && waiting.isNotEmpty ? '${texts.participants} (${waiting.length})' : texts.participants,
              onPressed: () => _openParticipants(theme, texts, avatar),
              icon: Icon(Icons.people_alt_outlined, color: theme.foregroundColor),
            ),
          ),
        ),
      ],
    ),
  );

  String _label(LiveParticipant p, PiShiftMeetingTexts texts) => p.isLocal
      ? '${p.displayName} (${texts.you})'
      : (p.role == 'host' ? '${p.displayName} (${texts.host})' : p.displayName);

  Widget _stage(ResolvedKitTheme theme, PiShiftMeetingTexts texts, KitAvatarBuilder avatar) {
    final visible = people.where((p) => p.role != 'waiting').toList();
    final sharer =
        visible.where((p) => p.screenShareEnabled && !p.isLocal).firstOrNull ??
        visible.where((p) => p.screenShareEnabled).firstOrNull;

    Widget tile(LiveParticipant p) =>
        KitVideoTile(participant: p, label: _label(p, texts), theme: theme, avatar: avatar);

    if (sharer != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: KitVideoTile(
                participant: sharer,
                label: texts.isSharing(sharer.isLocal ? texts.you : sharer.displayName),
                theme: theme,
                avatar: avatar,
                screenShare: true,
              ),
            ),
          ),
          _strip(visible, tile),
        ],
      );
    }

    if (_layout == MeetingLayout.speaker && visible.length > 1) {
      final featured =
          visible.where((p) => p.identity == _lastSpeaker).firstOrNull ??
          visible.where((p) => !p.isLocal).firstOrNull ??
          visible.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: tile(featured)),
          ),
          _strip(visible.where((p) => p != featured).toList(), tile),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final n = visible.length.clamp(1, 1000);
        final wide = box.maxWidth > box.maxHeight;
        final columns = n == 1
            ? 1
            : n == 2
            ? (wide ? 2 : 1)
            : n <= 4
            ? 2
            : (box.maxWidth >= 600 ? 3 : 2);
        final rows = (n / columns).ceil();
        const gap = 8.0;
        final width = (box.maxWidth - 16 - gap * (columns - 1)) / columns;
        final fitHeight = (box.maxHeight - 16 - gap * (rows - 1)) / rows;
        final height = fitHeight < 110 ? width * 4 / 3 : fitHeight;
        return GridView.builder(
          padding: const EdgeInsets.all(8),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            childAspectRatio: width / height,
          ),
          itemCount: visible.length,
          itemBuilder: (context, i) => tile(visible[i]),
        );
      },
    );
  }

  Widget _strip(List<LiveParticipant> people, Widget Function(LiveParticipant) tile) => SizedBox(
    height: 112,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(8),
      itemCount: people.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, i) => SizedBox(width: 84, child: tile(people[i])),
    ),
  );

  List<Widget> _controls(ResolvedKitTheme theme, PiShiftMeetingTexts texts) {
    final mine = me;
    final micOn = mine?.microphoneEnabled ?? false;
    final cameraOn = mine?.cameraEnabled ?? false;
    final sharing = mine?.screenShareEnabled ?? false;
    return [
      if (mine?.mayPublish('microphone') ?? false)
        KitControl(
          icon: micOn ? Icons.mic : Icons.mic_off,
          label: micOn ? texts.mute : texts.unmute,
          active: !micOn,
          onPressed: () => runAction(() => _setMicrophone(!micOn), texts.actionFailed),
          theme: theme,
        ),
      if (mine?.mayPublish('camera') ?? false) ...[
        KitControl(
          icon: cameraOn ? Icons.videocam : Icons.videocam_off,
          label: cameraOn ? texts.cameraOff : texts.cameraOn,
          active: !cameraOn,
          onPressed: () => runAction(() => widget.room.setCamera(!cameraOn), texts.actionFailed),
          theme: theme,
        ),
        KitControl(
          icon: Icons.cameraswitch,
          label: texts.switchCamera,
          toggle: false,
          onPressed: () => runAction(widget.room.switchCamera, texts.actionFailed),
          theme: theme,
        ),
      ],
      if (mine?.mayPublish('screen_share') ?? false)
        KitControl(
          icon: sharing ? Icons.stop_screen_share : Icons.screen_share,
          label: sharing ? texts.stopSharing : texts.shareScreen,
          active: sharing,
          onPressed: () => runAction(() => widget.room.setScreenShare(!sharing), texts.actionFailed),
          theme: theme,
        ),
      KitControl(
        icon: Icons.call_end,
        label: texts.leave,
        danger: true,
        onPressed: () => _askLeave(theme, texts),
        theme: theme,
      ),
    ];
  }

  void _openParticipants(ResolvedKitTheme theme, PiShiftMeetingTexts texts, KitAvatarBuilder avatar) {
    final a = widget.hostActions;
    final host = _isHost;
    void run(Future<void> Function() action) => runAction(action, texts.actionFailed);

    showKitSheet<void>(
      context: context,
      theme: theme,
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_people, _waiting]),
        builder: (context, _) {
          final inMeeting = _people.value.where((p) => p.role != 'waiting').toList();
          final waiting = host ? _waiting.value : const <MeetingGuest>[];
          Widget heading(String text) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Semantics(
              header: true,
              child: Text(text, style: theme.labelStyle.copyWith(color: theme.mutedForegroundColor)),
            ),
          );
          Widget actions(List<Widget> buttons) => Padding(
            padding: const EdgeInsetsDirectional.only(start: 72, end: 16, bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 4, children: buttons),
          );

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(texts.participants, style: theme.titleStyle.copyWith(fontSize: 18)),
              ),
              if (host && a.onMuteAll != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: KitTextButton(label: texts.muteAll, onPressed: () => run(a.onMuteAll!), theme: theme),
                  ),
                ),
              if (waiting.isNotEmpty) ...[
                heading('${texts.waiting} (${waiting.length})'),
                for (final g in waiting) ...[
                  ListTile(
                    leading: avatar(context, g.displayName, 40),
                    title: Text(g.displayName, style: theme.bodyStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                  actions([
                    if (a.onAdmit != null)
                      KitTextButton(
                        label: texts.admit,
                        onPressed: () => run(() => a.onAdmit!(g.identity)),
                        theme: theme,
                        filled: true,
                      ),
                    if (a.onDeny != null)
                      KitTextButton(label: texts.deny, onPressed: () => run(() => a.onDeny!(g.identity)), theme: theme),
                  ]),
                ],
              ],
              heading(texts.inMeeting(inMeeting.length)),
              for (final p in inMeeting) ...[
                ListTile(
                  leading: avatar(context, p.displayName, 40),
                  title: Text(_label(p, texts), style: theme.bodyStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Icon(
                    p.microphoneEnabled ? Icons.mic : Icons.mic_off,
                    color: p.microphoneEnabled ? theme.foregroundColor : theme.dangerColor,
                  ),
                ),
                if (host && !p.isLocal && p.role != 'host')
                  actions([
                    if (a.onMute != null && p.microphoneEnabled)
                      KitTextButton(
                        label: texts.muteParticipant,
                        onPressed: () => run(() => a.onMute!(p.identity)),
                        theme: theme,
                      ),
                    if (a.onRemove != null)
                      KitTextButton(
                        label: texts.remove,
                        onPressed: () => run(() => a.onRemove!(p.identity)),
                        theme: theme,
                        danger: true,
                      ),
                  ]),
              ],
            ],
          );
        },
      ),
    );
  }
}
