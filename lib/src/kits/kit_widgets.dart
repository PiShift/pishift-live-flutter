import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' show VideoTrackRenderer, VideoViewFit, VideoViewMirrorMode;

import '../models.dart';
import '../room.dart';
import 'kit_theme.dart';

/// Builds the picture shown for someone without video. Defaults to their initial.
typedef KitAvatarBuilder = Widget Function(BuildContext context, String name, double size);

/// A round control button. Its label is read out and shown as a tooltip, so
/// it never crowds a small screen.
class KitControl extends StatelessWidget {
  const KitControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.theme,
    this.active = false,
    this.danger = false,
    this.accent = false,
    this.toggle = true,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final ResolvedKitTheme theme;

  /// Drawn filled (e.g. muted, hand raised).
  final bool active;

  /// End or leave.
  final bool danger;

  /// The main action (accent colour).
  final bool accent;

  /// Reads out as a toggle (on or off) rather than a plain button.
  final bool toggle;

  /// A small count in the corner (e.g. raised hands).
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final background = danger
        ? theme.dangerColor
        : accent
        ? theme.accentColor
        : active
        ? theme.controlActiveColor
        : theme.controlColor;
    final foreground = danger
        ? Colors.white
        : accent
        ? theme.accentForegroundColor
        : active
        ? theme.controlActiveForegroundColor
        : theme.foregroundColor;
    final count = badge ?? 0;

    return Semantics(
      button: true,
      toggled: toggle && !danger ? active : null,
      label: count > 0 ? '$label ($count)' : label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: background,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: SizedBox.square(
                  dimension: theme.controlSize,
                  child: Icon(icon, color: foreground, size: theme.controlSize * 0.46),
                ),
              ),
            ),
            if (count > 0)
              PositionedDirectional(
                top: -4,
                end: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: theme.dangerColor, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A row of controls that wraps onto two lines when there is no room.
class KitControlBar extends StatelessWidget {
  const KitControlBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
    child: Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 10, children: children),
  );
}

/// A round avatar with the person's initial.
class KitAvatar extends StatelessWidget {
  const KitAvatar({super.key, required this.name, required this.size, required this.color});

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
          textScaler: TextScaler.noScaling,
          style: TextStyle(color: Colors.white, fontSize: size * 0.4, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// An avatar with a ring while the person talks.
class KitSpeakingAvatar extends StatelessWidget {
  const KitSpeakingAvatar({
    super.key,
    required this.name,
    required this.size,
    required this.speaking,
    required this.theme,
    required this.avatar,
  });

  final String name;
  final double size;
  final bool speaking;
  final ResolvedKitTheme theme;
  final KitAvatarBuilder avatar;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: speaking ? theme.speakingColor : Colors.transparent, width: 3),
    ),
    child: avatar(context, name, size),
  );
}

/// Someone's video (or avatar), with their name and microphone in a corner
/// and a ring while they talk.
class KitVideoTile extends StatelessWidget {
  const KitVideoTile({
    super.key,
    required this.participant,
    required this.label,
    required this.theme,
    required this.avatar,
    this.screenShare = false,
    this.showName = true,
    this.fit = VideoViewFit.cover,
    this.trailing,
  });

  final LiveParticipant participant;

  /// The name shown (e.g. "Amina (you)").
  final String label;
  final ResolvedKitTheme theme;
  final KitAvatarBuilder avatar;

  /// Shows their screen instead of their camera.
  final bool screenShare;
  final bool showName;
  final VideoViewFit fit;

  /// Extra marks after the name (e.g. a host badge).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = participant;
    final track = screenShare ? p.screenShareTrack : p.cameraTrack;
    return Semantics(
      label: label,
      container: true,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: theme.surfaceColor,
          borderRadius: BorderRadius.circular(theme.tileRadius),
          border: Border.all(color: p.isSpeaking && !screenShare ? theme.speakingColor : Colors.transparent, width: 3),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (track != null)
              VideoTrackRenderer(
                track,
                fit: screenShare ? VideoViewFit.contain : fit,
                mirrorMode: p.isLocal && !screenShare ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
              )
            else
              LayoutBuilder(
                builder: (context, size) =>
                    Center(child: avatar(context, p.displayName, (size.biggest.shortestSide * 0.4).clamp(24, 96))),
              ),
            if (showName)
              PositionedDirectional(
                start: 6,
                end: 6,
                bottom: 6,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!screenShare)
                          Icon(
                            p.microphoneEnabled ? Icons.mic : Icons.mic_off,
                            size: 14,
                            color: p.microphoneEnabled ? Colors.white : theme.dangerColor,
                          ),
                        if (!screenShare) const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.labelStyle.copyWith(color: Colors.white, fontSize: 12),
                          ),
                        ),
                        ?trailing,
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A small rounded label (e.g. "LIVE", the viewer count).
class KitPill extends StatelessWidget {
  const KitPill({super.key, required this.text, required this.color, this.icon, this.foreground = Colors.white});

  final String text;
  final Color color;
  final IconData? icon;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: foreground), const SizedBox(width: 4)],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: foreground, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// A notice across the screen, with optional buttons under the text.
class KitBanner extends StatelessWidget {
  const KitBanner({
    super.key,
    required this.text,
    required this.theme,
    this.icon,
    this.color,
    this.onTap,
    this.actions = const [],
  });

  final String text;
  final ResolvedKitTheme theme;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    button: onTap != null,
    child: Material(
      color: color ?? theme.surfaceColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (icon != null) ...[Icon(icon, color: theme.foregroundColor, size: 20), const SizedBox(width: 10)],
                  Expanded(child: Text(text, style: theme.bodyStyle.copyWith(fontSize: 14))),
                ],
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 4, children: actions),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// A text button for banners and sheets.
class KitTextButton extends StatelessWidget {
  const KitTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.theme,
    this.filled = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final ResolvedKitTheme theme;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? theme.dangerColor : theme.accentColor;
    final style = TextButton.styleFrom(
      foregroundColor: filled
          ? (danger ? Colors.white : theme.accentForegroundColor)
          : (danger ? color : theme.foregroundColor),
      backgroundColor: filled ? color : null,
      minimumSize: const Size(64, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
    return TextButton(
      onPressed: onPressed,
      style: style,
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// The room is over (ended, removed, connection lost): why, and a way out.
class KitEndedView extends StatelessWidget {
  const KitEndedView({super.key, required this.text, required this.closeLabel, required this.theme, this.onClose});

  final String text;
  final String closeLabel;
  final ResolvedKitTheme theme;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(text, style: theme.titleStyle, textAlign: TextAlign.center),
            ),
            if (onClose != null) ...[
              const SizedBox(height: 24),
              KitTextButton(label: closeLabel, onPressed: onClose, theme: theme, filled: true),
            ],
          ],
        ),
      ),
    ),
  );
}

/// A dark screen with light status bar icons (or the other way round).
class KitScaffold extends StatelessWidget {
  const KitScaffold({super.key, required this.theme, required this.child});
  final ResolvedKitTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = theme.backgroundColor.computeLuminance() < 0.5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: theme.backgroundColor,
        child: DefaultTextStyle.merge(style: theme.bodyStyle, child: child),
      ),
    );
  }
}

/// Follows a room for a kit's screen: everyone in it, the connection, why
/// it ended, and short notices (e.g. an action that failed).
mixin KitRoomWatcher<T extends StatefulWidget> on State<T> {
  PiShiftRoom get watchedRoom;

  List<LiveParticipant> people = const [];
  LiveConnectionState connection = LiveConnectionState.connected;

  /// Set when the room is over for us.
  LiveDisconnectReason? endedReason;
  String? notice;

  final List<StreamSubscription<Object?>> _roomSubscriptions = [];
  Timer? _noticeTimer;

  LiveParticipant? get me => people.where((p) => p.isLocal).firstOrNull;

  void watchRoom() {
    final room = watchedRoom;
    people = room.currentParticipants;
    connection = room.currentConnectionState;
    _roomSubscriptions
      ..add(
        room.participants.listen((next) {
          final previous = people;
          if (!mounted) return;
          setState(() => people = next);
          onParticipants(previous, next);
        }),
      )
      ..add(
        room.connectionState.listen((state) {
          if (mounted) setState(() => connection = state);
        }),
      )
      ..add(
        room.events.listen((event) {
          if (!mounted) return;
          if (event is Disconnected) {
            setState(() => endedReason = event.reason);
          }
          onRoomEvent(event);
        }),
      );
  }

  void unwatchRoom() {
    for (final s in _roomSubscriptions) {
      s.cancel();
    }
    _roomSubscriptions.clear();
    _noticeTimer?.cancel();
  }

  /// Called after [people] changed.
  void onParticipants(List<LiveParticipant> previous, List<LiveParticipant> next) {}

  /// Called for each room event.
  void onRoomEvent(LiveEvent event) {}

  /// Shows a short notice for a few seconds.
  void showNotice(String text) {
    _noticeTimer?.cancel();
    setState(() => notice = text);
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => notice = null);
    });
  }

  /// Runs an action; when it fails, shows [failed].
  Future<void> runAction(Future<void> Function()? action, String failed) async {
    if (action == null) return;
    try {
      await action();
    } catch (_) {
      if (mounted) showNotice(failed);
    }
    if (mounted) setState(() {});
  }
}

/// A bottom sheet in the kit's colours that keeps the screen's reading
/// direction (a kit wrapped in its own [Directionality] stays mirrored).
Future<T?> showKitSheet<T>({
  required BuildContext context,
  required ResolvedKitTheme theme,
  required WidgetBuilder builder,
}) {
  final direction = Directionality.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: theme.surfaceColor,
    showDragHandle: true,
    builder: (context) => Directionality(
      textDirection: direction,
      child: DefaultTextStyle.merge(
        style: theme.bodyStyle,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: builder(context),
        ),
      ),
    ),
  );
}
