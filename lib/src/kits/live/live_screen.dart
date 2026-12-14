import 'dart:async';

import 'package:flutter/material.dart';

import '../../chat.dart';
import '../../models.dart';
import '../../room.dart';
import '../../stage/stage.dart';
import '../kit_theme.dart';
import '../kit_widgets.dart';
import '../stage_requests.dart';
import 'live_texts.dart';

/// Something the host does to one person, done by your backend with its API
/// key (the app never holds it). Throw to report that it failed.
typedef StageMemberAction = Future<void> Function(String identity);

/// The host's buttons in the live kit, each wired to your backend:
///
/// * [onInvite]: `POST /api/v1/rooms/{room}/stage/{identity}/invite`
/// * [onBringUp]: `POST /api/v1/rooms/{room}/stage/{identity}/bring`
/// * [onSendBack]: `POST /api/v1/rooms/{room}/stage/{identity}/send-back` (also cancels an invitation)
/// * [onLowerHand]: `DELETE /api/v1/rooms/{room}/stage/{identity}/hand`
/// * [onEnd]: `POST /api/v1/lives/{id}/end`
///
/// A button whose callback is null is not shown.
@immutable
class PiShiftLiveHostActions {
  const PiShiftLiveHostActions({this.onInvite, this.onBringUp, this.onSendBack, this.onLowerHand, this.onEnd});

  final StageMemberAction? onInvite;
  final StageMemberAction? onBringUp;
  final StageMemberAction? onSendBack;
  final StageMemberAction? onLowerHand;
  final Future<void> Function()? onEnd;
}

/// A complete live stream screen for a [PiShiftRoom] joined with a live's
/// `join` (`POST /api/v1/lives/{id}/join` on your backend):
///
/// * the **host** (role `host`) sees their camera, mutes, flips, ends the
///   live, sees the viewer count and the requests to join;
/// * **viewers** see the host full screen, chat, and ask to join; a viewer
///   brought on (a co-host) shows next to the host for everyone, and their
///   camera and microphone turn on by themselves.
///
/// Chat goes over the room's data messages; [onMessage] sees every message
/// first and can hide (return null) or change it. Raising a hand and
/// answering an invitation use [stage] (your participant token); the host's
/// buttons call [hostActions].
///
/// Colours follow [PiShiftKitTheme], words [texts] (else the locale, Arabic
/// built in); the layout mirrors in right-to-left languages.
class PiShiftLiveScreen extends StatefulWidget {
  const PiShiftLiveScreen({
    super.key,
    required this.room,
    this.stage,
    this.chat,
    this.chatEnabled = true,
    this.onMessage,
    this.title,
    this.hostActions = const PiShiftLiveHostActions(),
    this.isHost,
    this.onLeave,
    this.theme,
    this.texts,
    this.avatarBuilder,
  });

  final PiShiftRoom room;

  /// For raising hands and answering invitations. Without it viewers only watch and chat.
  final PiShiftStage? stage;

  /// The chat to show; one is made (with [onMessage]) when null.
  final PiShiftChat? chat;
  final bool chatEnabled;

  /// Moderation: see each message before it shows; return null to hide it.
  final LiveChatModerator? onMessage;
  final String? title;
  final PiShiftLiveHostActions hostActions;

  /// Whether you are the host; by default, when your role is `host`.
  final bool? isHost;

  /// Called after you leave (or end the live), and from the "Close" button
  /// once the live is over, e.g. `Navigator.of(context).pop`.
  final VoidCallback? onLeave;
  final PiShiftKitTheme? theme;
  final PiShiftLiveTexts? texts;
  final KitAvatarBuilder? avatarBuilder;

  @override
  State<PiShiftLiveScreen> createState() => _PiShiftLiveScreenState();
}

class _PiShiftLiveScreenState extends State<PiShiftLiveScreen> with KitRoomWatcher<PiShiftLiveScreen> {
  late PiShiftChat _chat;
  bool _ownsChat = false;
  StreamSubscription<StageState>? _stageSubscription;
  final _input = TextEditingController();
  bool _left = false;

  @override
  PiShiftRoom get watchedRoom => widget.room;

  PiShiftStage? get stage => widget.stage;

  StageState get _stage => stage?.current ?? StageState.from(people);

  Stream<StageState> get _stageStates => stage?.states ?? widget.room.participants.map(StageState.from);

  bool get _isHost => widget.isHost ?? me?.role == 'host';

  @override
  void initState() {
    super.initState();
    watchRoom();
    _chat = widget.chat ?? PiShiftChat(widget.room, onMessage: widget.onMessage);
    _ownsChat = widget.chat == null;
    _stageSubscription = stage?.states.listen((_) {
      if (mounted) setState(() {});
    });
    stage?.refresh().ignore();
  }

  @override
  void didUpdateWidget(PiShiftLiveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.room, widget.room)) {
      unwatchRoom();
      endedReason = null;
      watchRoom();
    }
    if (!identical(oldWidget.stage, widget.stage)) {
      _stageSubscription?.cancel();
      _stageSubscription = stage?.states.listen((_) {
        if (mounted) setState(() {});
      });
      stage?.refresh().ignore();
    }
  }

  @override
  void dispose() {
    unwatchRoom();
    _stageSubscription?.cancel();
    if (_ownsChat) _chat.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  void onParticipants(List<LiveParticipant> previous, List<LiveParticipant> next) {
    // Brought on stage: publishing was just allowed, so turn the camera and microphone on.
    bool ready(LiveParticipant? p) => p != null && p.canPublish && StageMember.fromParticipant(p).isOnStage;
    final before = previous.where((p) => p.isLocal).firstOrNull;
    final now = next.where((p) => p.isLocal).firstOrNull;
    if (_isHost || now == null) return;
    if (ready(now) && !ready(before)) {
      final texts = _texts;
      runAction(() async {
        if (now.mayPublish('microphone')) await widget.room.setMicrophone(true);
        if (now.mayPublish('camera')) await widget.room.setCamera(true);
      }, texts.actionFailed);
    }
  }

  PiShiftLiveTexts get _texts => widget.texts ?? PiShiftLiveTexts.forLocale(Localizations.maybeLocaleOf(context));

  Future<void> _leave() async {
    _left = true;
    await runAction(widget.room.leave, _texts.actionFailed);
    widget.onLeave?.call();
  }

  Future<void> _end(ResolvedKitTheme theme, PiShiftLiveTexts texts) async {
    final direction = Directionality.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: direction,
        child: AlertDialog(
          backgroundColor: theme.surfaceColor,
          content: Text(texts.endLiveQuestion, style: theme.bodyStyle),
          actions: [
            KitTextButton(label: texts.cancel, onPressed: () => Navigator.of(context).pop(false), theme: theme),
            KitTextButton(
              label: texts.endLive,
              onPressed: () => Navigator.of(context).pop(true),
              theme: theme,
              filled: true,
              danger: true,
            ),
          ],
        ),
      ),
    );
    if (sure != true || !mounted) return;
    await runAction(widget.hostActions.onEnd, texts.actionFailed);
    await _leave();
  }

  Future<void> _send() async {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    await runAction(() => _chat.send(text), _texts.actionFailed);
  }

  void _openRequests(ResolvedKitTheme theme, PiShiftLiveTexts texts, KitAvatarBuilder avatar) {
    final actions = widget.hostActions;
    StageRequestAction? action(String label, StageMemberAction? run, {bool filled = false, bool danger = false}) =>
        run == null ? null : StageRequestAction(label, (m) => run(m.identity), filled: filled, danger: danger);

    showStageRequests(
      context: context,
      theme: theme,
      initial: _stage,
      states: _stageStates,
      builder: (stage) => StageRequestList(
        stage: stage,
        title: texts.raisedHands,
        emptyText: texts.noRequests,
        theme: theme,
        avatar: avatar,
        invitedLabel: texts.invitedLabel,
        onStageLabel: texts.coHost,
        onAction: (a, m) => runAction(() => a.run(m), texts.actionFailed),
        handActions: [
          ?action(texts.bringUp, actions.onBringUp, filled: true),
          ?action(texts.invite, actions.onInvite),
          ?action(texts.dismiss, actions.onLowerHand),
        ],
        invitedActions: [?action(texts.cancelInvitation, actions.onSendBack)],
        onStageActions: [?action(texts.sendBack, actions.onSendBack, danger: true)],
      ),
    );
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
        LiveDisconnectReason.left => _left ? texts.left : texts.liveEnded,
        LiveDisconnectReason.removed => texts.removed,
        LiveDisconnectReason.connectionLost => texts.connectionLost,
        _ => texts.liveEnded,
      };
      return KitScaffold(
        theme: theme,
        child: KitEndedView(text: text, closeLabel: texts.close, theme: theme, onClose: widget.onLeave),
      );
    }

    final stage = _stage;
    final host = _isHost ? me : people.where((p) => p.role == 'host').firstOrNull;
    final viewers = people.where((p) => p.role != 'host' && !(_isHost && p.isLocal)).length;
    final coHosts = [
      for (final m in stage.onStage)
        if (m.role != 'host') ?people.where((p) => p.identity == m.identity).firstOrNull,
    ];
    final mine = me;

    return KitScaffold(
      theme: theme,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The host, full screen.
          if (host != null)
            KitVideoTile(participant: host, label: host.displayName, theme: theme, avatar: avatar, showName: false)
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(texts.waitingForHost, style: theme.mutedStyle, textAlign: TextAlign.center),
              ),
            ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xCC000000)],
                  stops: [0, 0.2, 0.5, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _header(theme, texts, viewers),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (coHosts.isNotEmpty) _coHosts(coHosts, theme, texts, avatar),
                                ..._banners(theme, texts, stage),
                              ],
                            ),
                            if (widget.chatEnabled)
                              ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
                                child: LiveChatPanel(chat: _chat, theme: theme),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.chatEnabled && (mine?.canPublishData ?? false)) _chatInput(theme, texts),
                KitControlBar(
                  children: _isHost ? _hostControls(theme, texts, stage, avatar) : _viewerControls(theme, texts, stage),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(ResolvedKitTheme theme, PiShiftLiveTexts texts, int viewers) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              KitPill(text: texts.live, color: theme.dangerColor),
              Semantics(
                liveRegion: true,
                child: KitPill(text: texts.viewers(viewers), color: const Color(0x66000000), icon: Icons.visibility),
              ),
              if (connection == LiveConnectionState.reconnecting)
                KitPill(text: texts.reconnecting, color: const Color(0xFFB45309)),
              if (widget.title != null)
                Text(widget.title!, style: theme.labelStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        if (!_isHost)
          IconButton(
            tooltip: texts.leave,
            onPressed: _leave,
            icon: Icon(Icons.close, color: theme.foregroundColor),
          ),
      ],
    ),
  );

  Widget _coHosts(
    List<LiveParticipant> coHosts,
    ResolvedKitTheme theme,
    PiShiftLiveTexts texts,
    KitAvatarBuilder avatar,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in coHosts)
            SizedBox(
              width: 96,
              height: 128,
              child: KitVideoTile(
                participant: p,
                label: p.isLocal ? texts.you : p.displayName,
                theme: theme,
                avatar: avatar,
              ),
            ),
        ],
      ),
    ),
  );

  List<Widget> _banners(ResolvedKitTheme theme, PiShiftLiveTexts texts, StageState stage) {
    final banners = <Widget>[
      if (notice != null) KitBanner(text: notice!, theme: theme, icon: Icons.error_outline, color: theme.dangerColor),
      if (!_isHost && stage.isInvited && this.stage != null)
        KitBanner(
          text: texts.invited,
          theme: theme,
          icon: Icons.videocam,
          actions: [
            KitTextButton(
              label: texts.decline,
              onPressed: () => runAction(this.stage!.refuseInvitation, texts.actionFailed),
              theme: theme,
            ),
            KitTextButton(
              label: texts.accept,
              onPressed: () => runAction(this.stage!.acceptInvitation, texts.actionFailed),
              theme: theme,
              filled: true,
            ),
          ],
        )
      else if (!_isHost && stage.handRaised)
        KitBanner(text: texts.handRaised, theme: theme, icon: Icons.back_hand),
    ];
    return [for (final b in banners) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: b)];
  }

  Widget _chatInput(ResolvedKitTheme theme, PiShiftLiveTexts texts) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            style: theme.bodyStyle,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            maxLength: _chat.maxLength,
            decoration: InputDecoration(
              hintText: texts.chatHint,
              hintStyle: theme.mutedStyle,
              counterText: '',
              filled: true,
              fillColor: theme.surfaceColor.withValues(alpha: 0.85),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: texts.send,
          onPressed: _send,
          icon: Icon(Icons.send, color: theme.foregroundColor),
        ),
      ],
    ),
  );

  List<Widget> _mediaControls(ResolvedKitTheme theme, PiShiftLiveTexts texts) {
    final mine = me;
    final micOn = mine?.microphoneEnabled ?? false;
    final cameraOn = mine?.cameraEnabled ?? false;
    return [
      KitControl(
        icon: micOn ? Icons.mic : Icons.mic_off,
        label: micOn ? texts.mute : texts.unmute,
        active: !micOn,
        onPressed: () => runAction(() => widget.room.setMicrophone(!micOn), texts.actionFailed),
        theme: theme,
      ),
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
    ];
  }

  List<Widget> _hostControls(
    ResolvedKitTheme theme,
    PiShiftLiveTexts texts,
    StageState stage,
    KitAvatarBuilder avatar,
  ) => [
    ..._mediaControls(theme, texts),
    KitControl(
      icon: Icons.back_hand,
      label: texts.raisedHands,
      toggle: false,
      badge: stage.hands.where((m) => !m.isLocal).length,
      onPressed: () => _openRequests(theme, texts, avatar),
      theme: theme,
    ),
    KitControl(
      icon: Icons.stop_circle,
      label: texts.endLive,
      danger: true,
      onPressed: () => _end(theme, texts),
      theme: theme,
    ),
  ];

  List<Widget> _viewerControls(ResolvedKitTheme theme, PiShiftLiveTexts texts, StageState stage) {
    final s = this.stage;
    if (stage.isOnStage) {
      return [
        ..._mediaControls(theme, texts),
        if (s != null)
          KitControl(
            icon: Icons.logout,
            label: texts.leaveStage,
            danger: true,
            onPressed: () => runAction(s.leaveStage, texts.actionFailed),
            theme: theme,
          ),
      ];
    }
    return [
      if (s != null)
        KitControl(
          icon: Icons.back_hand,
          label: stage.handRaised ? texts.lowerHand : texts.raiseHand,
          active: stage.handRaised,
          accent: !stage.handRaised,
          onPressed: () => runAction(stage.handRaised ? s.lowerHand : s.raiseHand, texts.actionFailed),
          theme: theme,
        ),
    ];
  }
}

/// The chat's latest messages, newest at the bottom.
class LiveChatPanel extends StatelessWidget {
  const LiveChatPanel({super.key, required this.chat, required this.theme});

  final PiShiftChat chat;
  final ResolvedKitTheme theme;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<LiveChatMessage>>(
    stream: chat.messages,
    initialData: chat.current,
    builder: (context, snapshot) {
      final messages = snapshot.data ?? const <LiveChatMessage>[];
      return ListView.builder(
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: messages.length,
        itemBuilder: (context, i) {
          final m = messages[messages.length - 1 - i];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: const Color(0x73000000), borderRadius: BorderRadius.circular(12)),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${m.displayName}  ',
                        style: theme.labelStyle.copyWith(color: theme.mutedForegroundColor, fontSize: 13),
                      ),
                      TextSpan(text: m.text, style: theme.bodyStyle.copyWith(fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
