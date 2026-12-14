import 'dart:async';

import 'package:flutter/material.dart';

import '../../models.dart';
import '../../room.dart';
import '../../stage/stage.dart';
import '../kit_theme.dart';
import '../kit_widgets.dart';
import '../stage_requests.dart';
import 'audio_room_texts.dart';

/// The host's buttons in the audio room kit, each wired to your backend
/// (which holds the API key; the app never does). Throw to report a failure.
///
/// * [onBringUp]: `POST /api/v1/rooms/{room}/stage/{identity}/bring` (with `seat` when given)
/// * [onInvite]: `POST /api/v1/rooms/{room}/stage/{identity}/invite`
/// * [onSendBack]: `POST /api/v1/rooms/{room}/stage/{identity}/send-back` (also cancels an invitation)
/// * [onMute]: `POST /api/v1/audio-rooms/{id}/speakers/{identity}/mute`
/// * [onLockSeat]: `POST` (lock) or `DELETE` (unlock) `/api/v1/rooms/{room}/stage/seats/{seat}/lock`
/// * [onLowerHand]: `DELETE /api/v1/rooms/{room}/stage/{identity}/hand`
///
/// A button whose callback is null is not shown.
@immutable
class PiShiftAudioRoomHostActions {
  const PiShiftAudioRoomHostActions({
    this.onBringUp,
    this.onInvite,
    this.onSendBack,
    this.onMute,
    this.onLockSeat,
    this.onLowerHand,
  });

  final Future<void> Function(String identity, int? seat)? onBringUp;
  final Future<void> Function(String identity, int? seat)? onInvite;
  final Future<void> Function(String identity)? onSendBack;
  final Future<void> Function(String identity)? onMute;
  final Future<void> Function(int seat, bool locked)? onLockSeat;
  final Future<void> Function(String identity)? onLowerHand;
}

/// A complete audio room for a [PiShiftRoom] joined with an audio room's
/// `join` (`POST /api/v1/audio-rooms/{id}/join` on your backend): the host,
/// who always speaks, then the numbered seats (speakers with a ring while
/// they talk, muted, empty, invited or locked), then the listeners.
///
/// Listeners raise their hand and answer invitations through [stage]; once
/// on a seat their microphone turns on. The host opens a seat's menu (bring
/// someone up, move to listeners, mute, lock) and the raised hands; those
/// buttons call [hostActions]. Everyone can leave quietly.
///
/// Colours follow [PiShiftKitTheme], words [texts] (else the locale, Arabic
/// built in); the layout mirrors in right-to-left languages.
class PiShiftAudioRoomScreen extends StatefulWidget {
  const PiShiftAudioRoomScreen({
    super.key,
    required this.room,
    this.stage,
    this.title,
    this.hostActions = const PiShiftAudioRoomHostActions(),
    this.isHost,
    this.onLeave,
    this.theme,
    this.texts,
    this.avatarBuilder,
  });

  final PiShiftRoom room;

  /// Seats, raised hands and invitations. Without it, the seats come from the
  /// participants alone and listeners cannot raise their hand.
  final PiShiftStage? stage;
  final String? title;
  final PiShiftAudioRoomHostActions hostActions;

  /// Whether you are the host; by default, when your role is `host`.
  final bool? isHost;

  /// Called after you leave, and from the "Close" button once the room is
  /// over, e.g. `Navigator.of(context).pop`.
  final VoidCallback? onLeave;
  final PiShiftKitTheme? theme;
  final PiShiftAudioRoomTexts? texts;
  final KitAvatarBuilder? avatarBuilder;

  @override
  State<PiShiftAudioRoomScreen> createState() => _PiShiftAudioRoomScreenState();
}

class _PiShiftAudioRoomScreenState extends State<PiShiftAudioRoomScreen> with KitRoomWatcher<PiShiftAudioRoomScreen> {
  StreamSubscription<StageState>? _stageSubscription;
  bool _left = false;

  @override
  PiShiftRoom get watchedRoom => widget.room;

  PiShiftStage? get stage => widget.stage;
  StageState get _stage => stage?.current ?? StageState.from(people);
  Stream<StageState> get _stageStates => stage?.states ?? widget.room.participants.map(StageState.from);
  bool get _isHost => widget.isHost ?? me?.role == 'host';

  PiShiftAudioRoomTexts get _texts =>
      widget.texts ?? PiShiftAudioRoomTexts.forLocale(Localizations.maybeLocaleOf(context));

  @override
  void initState() {
    super.initState();
    watchRoom();
    _stageSubscription = stage?.states.listen((_) {
      if (mounted) setState(() {});
    });
    stage?.refresh().ignore();
  }

  @override
  void didUpdateWidget(PiShiftAudioRoomScreen oldWidget) {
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
    super.dispose();
  }

  @override
  void onParticipants(List<LiveParticipant> previous, List<LiveParticipant> next) {
    // On a seat and allowed to speak: turn the microphone on.
    bool ready(LiveParticipant? p) => p != null && p.canPublish && StageMember.fromParticipant(p).isOnStage;
    final before = previous.where((p) => p.isLocal).firstOrNull;
    final now = next.where((p) => p.isLocal).firstOrNull;
    if (!_isHost && ready(now) && !ready(before)) {
      runAction(() => widget.room.setMicrophone(true), _texts.actionFailed);
    }
  }

  Future<void> _leave() async {
    _left = true;
    await runAction(widget.room.leave, _texts.actionFailed);
    widget.onLeave?.call();
  }

  void _run(Future<void> Function() action) {
    Navigator.of(context).maybePop();
    runAction(action, _texts.actionFailed);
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
        LiveDisconnectReason.left => _left ? texts.left : texts.roomClosed,
        LiveDisconnectReason.removed => texts.removed,
        LiveDisconnectReason.connectionLost => texts.connectionLost,
        _ => texts.roomClosed,
      };
      return KitScaffold(
        theme: theme,
        child: KitEndedView(text: text, closeLabel: texts.close, theme: theme, onClose: widget.onLeave),
      );
    }

    final stage = _stage;
    final host = people.where((p) => p.role == 'host').firstOrNull;
    final onStage = {
      for (final m in stage.members)
        if (m.status != StageStatus.audience) m.identity,
    };
    final listeners = people.where((p) => p.role != 'host' && !onStage.contains(p.identity)).toList();
    final seats = stage.seats ?? stage.onStage.length;

    return KitScaffold(
      theme: theme,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (widget.title != null)
                    Semantics(
                      header: true,
                      child: Text(widget.title!, style: theme.titleStyle, maxLines: 3, overflow: TextOverflow.ellipsis),
                    ),
                  if (connection == LiveConnectionState.reconnecting)
                    KitPill(text: texts.reconnecting, color: const Color(0xFFB45309)),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final columns = (box.maxWidth / 104).floor().clamp(3, 6);
                  final width = (box.maxWidth - 24) / columns;
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    children: [
                      ..._banners(theme, texts, stage),
                      Wrap(
                        runSpacing: 12,
                        children: [
                          if (host != null)
                            SizedBox(
                              width: width,
                              child: _speakerTile(host, null, theme, texts, avatar, label: texts.host),
                            ),
                          for (var seat = 1; seat <= seats; seat++)
                            SizedBox(width: width, child: _seatTile(seat, stage, theme, texts, avatar)),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(
                          '${texts.listeners} (${listeners.length})',
                          style: theme.labelStyle.copyWith(color: theme.mutedForegroundColor),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (listeners.isEmpty) Text(texts.noListeners, style: theme.mutedStyle),
                      Wrap(
                        runSpacing: 10,
                        children: [
                          for (final p in listeners)
                            SizedBox(width: width, child: _listenerTile(p, stage, theme, texts, avatar)),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            KitControlBar(children: _controls(theme, texts, stage, avatar)),
          ],
        ),
      ),
    );
  }

  List<Widget> _banners(ResolvedKitTheme theme, PiShiftAudioRoomTexts texts, StageState stage) {
    final s = this.stage;
    final banners = <Widget>[
      if (notice != null) KitBanner(text: notice!, theme: theme, icon: Icons.error_outline, color: theme.dangerColor),
      if (!_isHost && stage.isInvited && s != null)
        KitBanner(
          text: texts.invited,
          theme: theme,
          icon: Icons.mic,
          actions: [
            KitTextButton(
              label: texts.decline,
              onPressed: () => runAction(s.refuseInvitation, texts.actionFailed),
              theme: theme,
            ),
            KitTextButton(
              label: texts.accept,
              onPressed: () => runAction(s.acceptInvitation, texts.actionFailed),
              theme: theme,
              filled: true,
            ),
          ],
        )
      else if (!_isHost && stage.handRaised)
        KitBanner(text: texts.handRaised, theme: theme, icon: Icons.back_hand),
    ];
    return [for (final b in banners) Padding(padding: const EdgeInsets.only(bottom: 8), child: b)];
  }

  Widget _speakerTile(
    LiveParticipant p,
    int? seat,
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
    KitAvatarBuilder avatar, {
    String? label,
    VoidCallback? onTap,
  }) {
    final name = p.isLocal ? texts.you : p.displayName;
    final caption = label ?? (seat == null ? null : texts.seat(seat));
    final spoken = [?caption, name, if (p.isSpeaking) texts.speaking, if (!p.microphoneEnabled) texts.muted].join(', ');

    return Semantics(
      label: spoken,
      button: onTap != null,
      container: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(theme.tileRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  KitSpeakingAvatar(
                    name: p.displayName,
                    size: 56,
                    speaking: p.isSpeaking,
                    theme: theme,
                    avatar: avatar,
                  ),
                  if (!p.microphoneEnabled)
                    PositionedDirectional(
                      end: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(color: theme.dangerColor, shape: BoxShape.circle),
                        child: const Icon(Icons.mic_off, size: 14, color: Colors.white),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.labelStyle.copyWith(fontSize: 13),
              ),
              if (caption != null)
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.mutedStyle.copyWith(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seatTile(
    int seat,
    StageState stage,
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
    KitAvatarBuilder avatar,
  ) {
    final holder = stage.atSeat(seat);
    final person = holder == null ? null : people.where((p) => p.identity == holder.identity).firstOrNull;
    final menu = _isHost ? () => _seatMenu(seat, holder, stage, theme, texts, avatar) : null;

    if (holder != null && person != null && holder.isOnStage) {
      return _speakerTile(person, seat, theme, texts, avatar, onTap: holder.isLocal ? null : menu);
    }

    final locked = stage.isLocked(seat);
    final invited = holder != null && holder.isInvited;
    final state = invited
        ? texts.invitedSeat
        : locked
        ? texts.lockedSeat
        : texts.emptySeat;
    return Semantics(
      label: [texts.seat(seat), if (invited) holder.displayName, state].join(', '),
      button: menu != null,
      container: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: menu,
        borderRadius: BorderRadius.circular(theme.tileRadius),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.surfaceColor,
                  border: Border.all(color: theme.controlColor, width: 2),
                ),
                child: invited
                    ? Opacity(opacity: 0.5, child: avatar(context, holder.displayName, 56))
                    : Icon(locked ? Icons.lock : Icons.event_seat, color: theme.mutedForegroundColor),
              ),
              const SizedBox(height: 6),
              Text(
                invited ? holder.displayName : texts.seat(seat),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.labelStyle.copyWith(fontSize: 13, color: theme.mutedForegroundColor),
              ),
              Text(
                state,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.mutedStyle.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _listenerTile(
    LiveParticipant p,
    StageState stage,
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
    KitAvatarBuilder avatar,
  ) {
    final hand = stage.members.where((m) => m.identity == p.identity).firstOrNull?.handRaised ?? false;
    final name = p.isLocal ? texts.you : p.displayName;
    final menu = _isHost && !p.isLocal ? () => _listenerMenu(p, hand, stage, theme, texts) : null;
    return Semantics(
      label: [name, if (hand) texts.handUp].join(', '),
      button: menu != null,
      container: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: menu,
        borderRadius: BorderRadius.circular(theme.tileRadius),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  avatar(context, p.displayName, 44),
                  if (hand)
                    PositionedDirectional(
                      end: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(color: theme.accentColor, shape: BoxShape.circle),
                        child: Icon(Icons.back_hand, size: 12, color: theme.accentForegroundColor),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.labelStyle.copyWith(fontSize: 12, color: theme.mutedForegroundColor),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menuItem(
    IconData icon,
    String label,
    ResolvedKitTheme theme,
    Future<void> Function() action, {
    bool danger = false,
  }) => ListTile(
    leading: Icon(icon, color: danger ? theme.dangerColor : theme.foregroundColor),
    title: Text(label, style: theme.bodyStyle.copyWith(color: danger ? theme.dangerColor : null)),
    onTap: () => _run(action),
  );

  void _seatMenu(
    int seat,
    StageMember? holder,
    StageState stage,
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
    KitAvatarBuilder avatar,
  ) {
    final a = widget.hostActions;
    final locked = stage.isLocked(seat);
    final candidates = [
      ...stage.hands.where((m) => !m.isLocal && m.role != 'host' && m.status == StageStatus.audience),
      ...stage.members.where(
        (m) => !m.isLocal && m.role != 'host' && m.status == StageStatus.audience && !m.handRaised,
      ),
    ];

    showKitSheet<void>(
      context: context,
      theme: theme,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              holder == null ? texts.seat(seat) : '${texts.seat(seat)} · ${holder.displayName}',
              style: theme.titleStyle.copyWith(fontSize: 18),
            ),
          ),
          if (holder != null && holder.isOnStage) ...[
            if (a.onMute != null) _menuItem(Icons.mic_off, texts.muteSpeaker, theme, () => a.onMute!(holder.identity)),
            if (a.onSendBack != null)
              _menuItem(
                Icons.arrow_downward,
                texts.sendBack,
                theme,
                () => a.onSendBack!(holder.identity),
                danger: true,
              ),
          ] else if (holder != null && holder.isInvited) ...[
            if (a.onSendBack != null)
              _menuItem(Icons.close, texts.cancelInvitation, theme, () => a.onSendBack!(holder.identity)),
          ] else ...[
            if (a.onLockSeat != null)
              _menuItem(
                locked ? Icons.lock_open : Icons.lock,
                locked ? texts.unlockSeat : texts.lockSeat,
                theme,
                () => a.onLockSeat!(seat, !locked),
              ),
            if (!locked && a.onBringUp != null && candidates.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(texts.bringSomeoneUp, style: theme.labelStyle.copyWith(color: theme.mutedForegroundColor)),
              ),
              for (final m in candidates)
                ListTile(
                  leading: avatar(context, m.displayName, 36),
                  title: Text(m.displayName, style: theme.bodyStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: m.handRaised ? Icon(Icons.back_hand, color: theme.accentColor) : null,
                  onTap: () => _run(() => a.onBringUp!(m.identity, seat)),
                ),
            ],
          ],
        ],
      ),
    );
  }

  void _listenerMenu(
    LiveParticipant p,
    bool hand,
    StageState stage,
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
  ) {
    final a = widget.hostActions;
    showKitSheet<void>(
      context: context,
      theme: theme,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(p.displayName, style: theme.titleStyle.copyWith(fontSize: 18)),
          ),
          if (a.onBringUp != null && stage.firstFreeSeat != null)
            _menuItem(Icons.arrow_upward, texts.bringUp, theme, () => a.onBringUp!(p.identity, null)),
          if (a.onInvite != null && stage.firstFreeSeat != null)
            _menuItem(Icons.mic, texts.invite, theme, () => a.onInvite!(p.identity, null)),
          if (hand && a.onLowerHand != null)
            _menuItem(Icons.pan_tool_alt, texts.dismiss, theme, () => a.onLowerHand!(p.identity)),
        ],
      ),
    );
  }

  void _openHands(ResolvedKitTheme theme, PiShiftAudioRoomTexts texts, KitAvatarBuilder avatar) {
    final a = widget.hostActions;
    showStageRequests(
      context: context,
      theme: theme,
      initial: _stage,
      states: _stageStates,
      builder: (stage) => StageRequestList(
        stage: StageState(
          members: stage.members.where((m) => m.status == StageStatus.audience).toList(),
          seats: stage.seats,
          lockedSeats: stage.lockedSeats,
        ),
        title: texts.raisedHands,
        emptyText: texts.noHands,
        theme: theme,
        avatar: avatar,
        onAction: (action, m) => runAction(() => action.run(m), texts.actionFailed),
        handActions: [
          if (a.onBringUp != null)
            StageRequestAction(texts.bringUp, (m) => a.onBringUp!(m.identity, null), filled: true),
          if (a.onInvite != null) StageRequestAction(texts.invite, (m) => a.onInvite!(m.identity, null)),
          if (a.onLowerHand != null) StageRequestAction(texts.dismiss, (m) => a.onLowerHand!(m.identity)),
        ],
      ),
    );
  }

  List<Widget> _controls(
    ResolvedKitTheme theme,
    PiShiftAudioRoomTexts texts,
    StageState stage,
    KitAvatarBuilder avatar,
  ) {
    final s = this.stage;
    final mine = me;
    final micOn = mine?.microphoneEnabled ?? false;
    final speaks = _isHost || stage.isOnStage;
    return [
      if (speaks)
        KitControl(
          icon: micOn ? Icons.mic : Icons.mic_off,
          label: micOn ? texts.mute : texts.unmute,
          active: !micOn,
          onPressed: () => runAction(() => widget.room.setMicrophone(!micOn), texts.actionFailed),
          theme: theme,
        ),
      if (_isHost)
        KitControl(
          icon: Icons.back_hand,
          label: texts.raisedHands,
          toggle: false,
          badge: stage.hands.where((m) => !m.isLocal && m.status == StageStatus.audience).length,
          onPressed: () => _openHands(theme, texts, avatar),
          theme: theme,
        ),
      if (!_isHost && stage.isOnStage && s != null)
        KitControl(
          icon: Icons.arrow_downward,
          label: texts.leaveStage,
          toggle: false,
          onPressed: () => runAction(s.leaveStage, texts.actionFailed),
          theme: theme,
        ),
      if (!speaks && s != null)
        KitControl(
          icon: Icons.back_hand,
          label: stage.handRaised ? texts.lowerHand : texts.raiseHand,
          active: stage.handRaised,
          accent: !stage.handRaised,
          onPressed: () => runAction(stage.handRaised ? s.lowerHand : s.raiseHand, texts.actionFailed),
          theme: theme,
        ),
      KitControl(icon: Icons.logout, label: texts.leaveQuietly, danger: true, onPressed: _leave, theme: theme),
    ];
  }
}
