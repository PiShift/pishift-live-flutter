import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' show VideoTrackRenderer, VideoViewFit, VideoViewMirrorMode;

import '../../models.dart';
import '../call.dart';
import 'call_texts.dart';
import 'call_theme.dart';

/// Builds the picture shown for someone without video. Defaults to their initial.
typedef CallAvatarBuilder = Widget Function(BuildContext context, String name, double size);

/// A complete call screen for a [PiShiftCall]: ringing (a call you placed),
/// in-call voice or video, and how it ended. Push it when [PiShiftCalls.calls]
/// hands you a call; [onClose] runs a moment after the call is over.
///
/// Colours and fonts follow [PiShiftCallTheme] (from [theme] or your app's
/// theme). Texts follow [texts], else the locale (Arabic built in). The layout
/// mirrors in right-to-left languages.
class PiShiftCallScreen extends StatefulWidget {
  const PiShiftCallScreen({
    super.key,
    required this.call,
    this.onClose,
    this.theme,
    this.texts,
    this.avatarBuilder,
    this.closeAfter = const Duration(seconds: 2),
  });

  final PiShiftCall call;

  /// Called [closeAfter] once the call is over, e.g. `Navigator.of(context).pop`.
  final VoidCallback? onClose;
  final PiShiftCallTheme? theme;
  final PiShiftCallTexts? texts;
  final CallAvatarBuilder? avatarBuilder;
  final Duration closeAfter;

  @override
  State<PiShiftCallScreen> createState() => _PiShiftCallScreenState();
}

class _PiShiftCallScreenState extends State<PiShiftCallScreen> with WidgetsBindingObserver {
  StreamSubscription<CallStatus>? _status;
  StreamSubscription<bool>? _microphone;
  Timer? _ticker;
  Timer? _closer;
  DateTime? _connectedAt;
  Duration _talked = Duration.zero;
  CallEnd? _end;

  PiShiftCall get call => widget.call;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attach();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back on screen (e.g. after answering on the lock screen): the permission
    // prompt can show now, so try the microphone again.
    if (state == AppLifecycleState.resumed && call.microphoneFailed && !call.isOver) {
      _run(call.retryMicrophone);
    }
  }

  @override
  void didUpdateWidget(PiShiftCallScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.call, widget.call)) {
      _detach();
      _connectedAt = null;
      _talked = Duration.zero;
      _end = null;
      _attach();
    }
  }

  void _attach() {
    final current = call;
    if (current.status == CallStatus.connected) _startClock();
    _status = current.statusChanges.listen((status) {
      if (status == CallStatus.connected) _startClock();
      if (mounted) setState(() {});
    });
    _microphone = current.microphoneFailedChanges.listen((_) {
      if (mounted) setState(() {});
    });
    current.ended.then((end) {
      // Ignore a call this screen no longer shows.
      if (!identical(current, call)) return;
      _ticker?.cancel();
      _ticker = null;
      if (!mounted) return;
      setState(() => _end = end);
      _closer = Timer(widget.closeAfter, () => widget.onClose?.call());
    });
  }

  void _detach() {
    _status?.cancel();
    _status = null;
    _microphone?.cancel();
    _microphone = null;
    _ticker?.cancel();
    _ticker = null;
    _closer?.cancel();
    _closer = null;
  }

  void _startClock() {
    _connectedAt ??= clock.now();
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _talked = clock.now().difference(_connectedAt!));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftCallTheme.of(context, widget.theme);
    final texts = widget.texts ?? PiShiftCallTexts.forLocale(Localizations.maybeLocaleOf(context));
    final avatar = widget.avatarBuilder ?? _initialAvatar(theme);

    final dark = theme.backgroundColor.computeLuminance() < 0.5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: theme.backgroundColor,
        child: _withMicrophoneBanner(
          theme,
          texts,
          StreamBuilder<List<LiveParticipant>>(
            stream: call.room.participants,
            initialData: call.room.currentParticipants,
            builder: (context, snapshot) {
              final people = snapshot.data ?? const <LiveParticipant>[];
              final me = people.where((p) => p.isLocal).firstOrNull;
              final peer = people.where((p) => !p.isLocal).firstOrNull;

              final micOff = call.muted || call.microphoneFailed;
              final end = _end;
              if (end != null) {
                return CallEndedView(
                  name: call.peerName,
                  text: texts.endedText(end),
                  duration: _connectedAt == null ? null : _talked,
                  theme: theme,
                  avatar: avatar,
                );
              }

              if (call.status == CallStatus.ringing) {
                return OutgoingCallView(
                  name: call.peerName,
                  status: texts.calling,
                  local: call.video ? me : null,
                  muted: micOff,
                  speakerOn: call.speakerOn,
                  onMute: () => _run(() => call.setMuted(!micOff)),
                  onSpeaker: () => _run(() => call.setSpeakerOn(!call.speakerOn)),
                  onEnd: () => _run(call.hangUp),
                  theme: theme,
                  texts: texts,
                  avatar: avatar,
                );
              }

              return StreamBuilder<LiveConnectionState>(
                stream: call.room.connectionState,
                initialData: call.room.currentConnectionState,
                builder: (context, connection) {
                  final status = connection.data == LiveConnectionState.reconnecting
                      ? texts.reconnecting
                      : call.status == CallStatus.connected
                      ? PiShiftCallTexts.duration(_talked)
                      : texts.connecting;

                  if (call.video) {
                    return VideoCallView(
                      name: call.peerName,
                      status: status,
                      peer: peer,
                      local: me,
                      muted: micOff,
                      cameraOn: me?.cameraEnabled ?? false,
                      onMute: () => _run(() => call.setMuted(!micOff)),
                      onCamera: () => _run(() => call.setCamera(!(me?.cameraEnabled ?? false))),
                      onSwitchCamera: () => _run(call.switchCamera),
                      onEnd: () => _run(call.hangUp),
                      theme: theme,
                      texts: texts,
                      avatar: avatar,
                    );
                  }
                  return VoiceCallView(
                    name: call.peerName,
                    status: status,
                    speaking: peer?.isSpeaking ?? false,
                    muted: micOff,
                    speakerOn: call.speakerOn,
                    onMute: () => _run(() => call.setMuted(!micOff)),
                    onSpeaker: () => _run(() => call.setSpeakerOn(!call.speakerOn)),
                    onEnd: () => _run(call.hangUp),
                    theme: theme,
                    texts: texts,
                    avatar: avatar,
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _withMicrophoneBanner(ResolvedCallTheme theme, PiShiftCallTexts texts, Widget view) {
    if (!call.microphoneFailed || _end != null) return view;
    return Stack(
      children: [
        view,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Semantics(
                button: true,
                child: Material(
                  color: theme.endColor,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _run(call.retryMicrophone),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.mic_off, color: Colors.white),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(texts.microphoneOff, style: const TextStyle(color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Runs a control and redraws (mute and speaker are not streamed).
  Future<void> _run(Future<void> Function() action) async {
    await action();
    if (mounted) setState(() {});
  }

  static CallAvatarBuilder _initialAvatar(ResolvedCallTheme theme) =>
      (context, name, size) => CallAvatar(name: name, size: size, color: theme.avatarColor);
}

/// A round avatar with the person's initial.
class CallAvatar extends StatelessWidget {
  const CallAvatar({super.key, required this.name, required this.size, required this.color});

  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          initial,
          style: TextStyle(color: Colors.white, fontSize: size * 0.4, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// A round call control with its label under it.
class CallControl extends StatelessWidget {
  const CallControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.theme,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final ResolvedCallTheme theme;

  /// Drawn filled (e.g. muted, speaker on).
  final bool active;

  /// The end-call button.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final background = danger
        ? theme.endColor
        : active
        ? theme.controlActiveColor
        : theme.controlColor;
    final foreground = !danger && active ? theme.controlActiveForegroundColor : theme.foregroundColor;

    return Semantics(
      button: true,
      toggled: danger ? null : active,
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: background,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(
                dimension: theme.controlSize,
                child: Icon(icon, color: foreground, size: theme.controlSize * 0.42),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: theme.controlSize + 24,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.statusStyle.copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final c in children) Flexible(child: c)],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.status, required this.theme});
  final String name;
  final String status;
  final ResolvedCallTheme theme;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(name, style: theme.nameStyle, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Text(status, style: theme.statusStyle, textAlign: TextAlign.center),
      ),
    ],
  );
}

/// The screen of a call you placed while the other side rings.
class OutgoingCallView extends StatelessWidget {
  const OutgoingCallView({
    super.key,
    required this.name,
    required this.status,
    required this.muted,
    required this.speakerOn,
    required this.onMute,
    required this.onSpeaker,
    required this.onEnd,
    required this.theme,
    required this.texts,
    required this.avatar,
    this.local,
  });

  final String name;
  final String status;

  /// You, with your camera as the background on a video call.
  final LiveParticipant? local;
  final bool muted;
  final bool speakerOn;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;
  final VoidCallback onEnd;
  final ResolvedCallTheme theme;
  final PiShiftCallTexts texts;
  final CallAvatarBuilder avatar;

  @override
  Widget build(BuildContext context) {
    final preview = local?.cameraTrack;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (preview != null) ...[
          VideoTrackRenderer(preview, fit: VideoViewFit.cover, mirrorMode: VideoViewMirrorMode.mirror),
          ColoredBox(color: theme.backgroundColor.withValues(alpha: 0.55)),
        ],
        SafeArea(
          child: Column(
            children: [
              const Spacer(),
              avatar(context, name, 112),
              const SizedBox(height: 24),
              _Header(name: name, status: status, theme: theme),
              const Spacer(flex: 2),
              _Controls([
                CallControl(
                  icon: muted ? Icons.mic_off : Icons.mic,
                  label: muted ? texts.unmute : texts.mute,
                  active: muted,
                  onPressed: onMute,
                  theme: theme,
                ),
                CallControl(
                  icon: Icons.volume_up,
                  label: texts.speaker,
                  active: speakerOn,
                  onPressed: onSpeaker,
                  theme: theme,
                ),
                CallControl(
                  icon: Icons.call_end,
                  label: texts.cancelCall,
                  danger: true,
                  onPressed: onEnd,
                  theme: theme,
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}

/// A voice call in progress.
class VoiceCallView extends StatelessWidget {
  const VoiceCallView({
    super.key,
    required this.name,
    required this.status,
    required this.speaking,
    required this.muted,
    required this.speakerOn,
    required this.onMute,
    required this.onSpeaker,
    required this.onEnd,
    required this.theme,
    required this.texts,
    required this.avatar,
  });

  final String name;

  /// The timer, or connecting / reconnecting.
  final String status;

  /// The other side is talking (a ring around the avatar).
  final bool speaking;
  final bool muted;
  final bool speakerOn;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;
  final VoidCallback onEnd;
  final ResolvedCallTheme theme;
  final PiShiftCallTexts texts;
  final CallAvatarBuilder avatar;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        const Spacer(),
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: speaking ? theme.avatarColor : Colors.transparent, width: 3),
          ),
          child: avatar(context, name, 112),
        ),
        const SizedBox(height: 24),
        _Header(name: name, status: status, theme: theme),
        const Spacer(flex: 2),
        _Controls([
          CallControl(
            icon: muted ? Icons.mic_off : Icons.mic,
            label: muted ? texts.unmute : texts.mute,
            active: muted,
            onPressed: onMute,
            theme: theme,
          ),
          CallControl(
            icon: Icons.volume_up,
            label: texts.speaker,
            active: speakerOn,
            onPressed: onSpeaker,
            theme: theme,
          ),
          CallControl(icon: Icons.call_end, label: texts.endCall, danger: true, onPressed: onEnd, theme: theme),
        ]),
      ],
    ),
  );
}

/// A video call in progress: the other side full screen, you in a corner.
class VideoCallView extends StatelessWidget {
  const VideoCallView({
    super.key,
    required this.name,
    required this.status,
    required this.muted,
    required this.cameraOn,
    required this.onMute,
    required this.onCamera,
    required this.onSwitchCamera,
    required this.onEnd,
    required this.theme,
    required this.texts,
    required this.avatar,
    this.peer,
    this.local,
  });

  final String name;
  final String status;
  final LiveParticipant? peer;
  final LiveParticipant? local;
  final bool muted;
  final bool cameraOn;
  final VoidCallback onMute;
  final VoidCallback onCamera;
  final VoidCallback onSwitchCamera;
  final VoidCallback onEnd;
  final ResolvedCallTheme theme;
  final PiShiftCallTexts texts;
  final CallAvatarBuilder avatar;

  @override
  Widget build(BuildContext context) {
    final remote = peer?.screenShareTrack ?? peer?.cameraTrack;
    final mine = local?.cameraTrack;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (remote != null)
          VideoTrackRenderer(remote, fit: VideoViewFit.cover)
        else
          Center(child: avatar(context, name, 112)),
        // Legibility of the header and controls over video.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
              stops: [0, 0.22, 0.65, 1],
            ),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 152, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.nameStyle.copyWith(fontSize: 20),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Semantics(liveRegion: true, child: Text(status, style: theme.statusStyle)),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              _Controls([
                CallControl(
                  icon: muted ? Icons.mic_off : Icons.mic,
                  label: muted ? texts.unmute : texts.mute,
                  active: muted,
                  onPressed: onMute,
                  theme: theme,
                ),
                CallControl(
                  icon: cameraOn ? Icons.videocam : Icons.videocam_off,
                  label: cameraOn ? texts.cameraOff : texts.cameraOn,
                  active: !cameraOn,
                  onPressed: onCamera,
                  theme: theme,
                ),
                CallControl(
                  icon: Icons.cameraswitch,
                  label: texts.switchCamera,
                  onPressed: onSwitchCamera,
                  theme: theme,
                ),
                CallControl(icon: Icons.call_end, label: texts.endCall, danger: true, onPressed: onEnd, theme: theme),
              ]),
            ],
          ),
        ),
        // Your preview, top corner on the reading-end side.
        PositionedDirectional(
          top: MediaQuery.paddingOf(context).top + 16,
          end: 16,
          width: 112,
          height: 160,
          child: Semantics(
            label: texts.you,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(theme.previewRadius),
              child: ColoredBox(
                color: theme.controlColor,
                child: mine != null && cameraOn
                    ? VideoTrackRenderer(mine, fit: VideoViewFit.cover, mirrorMode: VideoViewMirrorMode.mirror)
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.videocam_off, color: theme.mutedForegroundColor),
                            const SizedBox(height: 6),
                            Text(
                              texts.cameraOffLabel,
                              textAlign: TextAlign.center,
                              style: theme.statusStyle.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// How the call ended, shown briefly before the screen closes.
class CallEndedView extends StatelessWidget {
  const CallEndedView({
    super.key,
    required this.name,
    required this.text,
    required this.theme,
    required this.avatar,
    this.duration,
  });

  final String name;
  final String text;

  /// How long you talked, when the call connected.
  final Duration? duration;
  final ResolvedCallTheme theme;
  final CallAvatarBuilder avatar;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(opacity: 0.6, child: avatar(context, name, 96)),
          const SizedBox(height: 24),
          _Header(
            name: name,
            status: duration == null ? text : '$text · ${PiShiftCallTexts.duration(duration!)}',
            theme: theme,
          ),
        ],
      ),
    ),
  );
}
