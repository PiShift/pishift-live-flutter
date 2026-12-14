import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../kit_theme.dart';
import '../kit_widgets.dart';
import 'meeting_texts.dart';

/// What someone chose before joining a meeting.
@immutable
class MeetingJoinChoices {
  const MeetingJoinChoices({required this.name, required this.microphone, required this.camera});

  /// The name typed in (send it to your backend's join call).
  final String name;
  final bool microphone;
  final bool camera;
}

/// Starts the camera for the preview; null when there is none.
typedef CameraPreviewFactory = Future<lk.VideoTrack?> Function();

/// The screen before a meeting: a camera preview, microphone and camera
/// switches, and a name. [onJoin] gets the choices: ask your backend for the
/// way in (`POST /api/v1/meetings/{id}/join`), join a [PiShiftRoom] with
/// them, then show [PiShiftMeetingScreen]. Throw to show that joining failed.
///
/// The preview camera stops before [onJoin] runs, so the room can use it.
class PiShiftMeetingPreJoin extends StatefulWidget {
  const PiShiftMeetingPreJoin({
    super.key,
    required this.onJoin,
    this.title,
    this.initialName = '',
    this.askName = true,
    this.initialMicrophone = true,
    this.initialCamera = true,
    this.cameraPreview,
    this.theme,
    this.texts,
    this.avatarBuilder,
  });

  final Future<void> Function(MeetingJoinChoices choices) onJoin;

  /// The meeting's title.
  final String? title;
  final String initialName;

  /// Shows the name field (hide it when your app already knows the name).
  final bool askName;
  final bool initialMicrophone;
  final bool initialCamera;

  /// Makes the preview's camera track; LiveKit's front camera by default.
  final CameraPreviewFactory? cameraPreview;
  final PiShiftKitTheme? theme;
  final PiShiftMeetingTexts? texts;
  final KitAvatarBuilder? avatarBuilder;

  @override
  State<PiShiftMeetingPreJoin> createState() => _PiShiftMeetingPreJoinState();
}

class _PiShiftMeetingPreJoinState extends State<PiShiftMeetingPreJoin> {
  late final _name = TextEditingController(text: widget.initialName);
  late bool _microphone = widget.initialMicrophone;
  late bool _camera = widget.initialCamera;
  lk.VideoTrack? _preview;
  bool _joining = false;
  bool _failed = false;
  int _previewRequest = 0;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    if (_camera) _startPreview();
  }

  @override
  void dispose() {
    _previewRequest++;
    _stopPreview();
    _name.dispose();
    super.dispose();
  }

  Future<void> _startPreview() async {
    final request = ++_previewRequest;
    lk.VideoTrack? track;
    try {
      track = await (widget.cameraPreview ?? _defaultPreview)();
    } catch (_) {
      track = null; // No camera or no permission: the switch stays, the preview shows "camera off".
    }
    if (request != _previewRequest || !mounted) {
      await track?.stop();
      return;
    }
    setState(() => _preview = track);
  }

  static Future<lk.VideoTrack?> _defaultPreview() => lk.LocalVideoTrack.createCameraTrack();

  void _stopPreview() {
    final track = _preview;
    _preview = null;
    track?.stop();
  }

  void _toggleCamera() {
    setState(() => _camera = !_camera);
    if (_camera) {
      _startPreview();
    } else {
      _previewRequest++;
      setState(_stopPreview);
    }
  }

  Future<void> _join() async {
    setState(() {
      _joining = true;
      _failed = false;
    });
    _previewRequest++;
    _stopPreview();
    try {
      await widget.onJoin(MeetingJoinChoices(name: _name.text.trim(), microphone: _microphone, camera: _camera));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      if (mounted && _camera) _startPreview();
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftKitTheme.of(context, widget.theme);
    final texts = widget.texts ?? PiShiftMeetingTexts.forLocale(Localizations.maybeLocaleOf(context));
    final avatar =
        widget.avatarBuilder ?? ((context, name, size) => KitAvatar(name: name, size: size, color: theme.avatarColor));
    final preview = _preview;
    final canJoin = !_joining && (!widget.askName || _name.text.trim().isNotEmpty);

    return KitScaffold(
      theme: theme,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.title ?? texts.readyToJoin,
                      style: theme.titleStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (widget.title != null) ...[
                    const SizedBox(height: 4),
                    Text(texts.readyToJoin, style: theme.mutedStyle, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
                    child: AspectRatio(
                      aspectRatio: 3 / 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(theme.tileRadius),
                        child: ColoredBox(
                          color: theme.surfaceColor,
                          child: preview != null && _camera
                              ? lk.VideoTrackRenderer(
                                  preview,
                                  fit: lk.VideoViewFit.cover,
                                  mirrorMode: lk.VideoViewMirrorMode.mirror,
                                )
                              : Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      avatar(context, _name.text.isEmpty ? '?' : _name.text, 72),
                                      const SizedBox(height: 8),
                                      Text(texts.cameraOffLabel, style: theme.mutedStyle),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  KitControlBar(
                    children: [
                      KitControl(
                        icon: _microphone ? Icons.mic : Icons.mic_off,
                        label: _microphone ? texts.mute : texts.unmute,
                        active: !_microphone,
                        onPressed: () => setState(() => _microphone = !_microphone),
                        theme: theme,
                      ),
                      KitControl(
                        icon: _camera ? Icons.videocam : Icons.videocam_off,
                        label: _camera ? texts.cameraOff : texts.cameraOn,
                        active: !_camera,
                        onPressed: _toggleCamera,
                        theme: theme,
                      ),
                    ],
                  ),
                  if (widget.askName) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _name,
                      style: theme.bodyStyle,
                      textInputAction: TextInputAction.done,
                      maxLength: 255,
                      onSubmitted: (_) => canJoin ? _join() : null,
                      decoration: InputDecoration(
                        labelText: texts.yourName,
                        labelStyle: theme.mutedStyle,
                        counterText: '',
                        filled: true,
                        fillColor: theme.surfaceColor,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                  if (_failed) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(texts.joinFailed, style: theme.bodyStyle.copyWith(color: theme.dangerColor)),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: canJoin ? _join : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.accentColor,
                      foregroundColor: theme.accentForegroundColor,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(_joining ? texts.joining : texts.join, textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
