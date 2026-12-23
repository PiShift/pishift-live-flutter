import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pishift_live/pishift_live.dart';

import 'kits.dart';

/// Example: paste the `url` and `token` your backend got from PiShift Live's
/// POST /api/v1/tokens, or pass them at build time:
///
///   flutter run --dart-define=PISHIFT_URL=wss://… --dart-define=PISHIFT_TOKEN=… \
///               --dart-define=PISHIFT_API=https://api.live.pishift.co
///
/// For a call, start it from your backend (POST /api/v1/calls), turn on
/// "Join as a call" and paste the caller's join `url` and `token` with the call
/// id (or pass --dart-define=PISHIFT_CALL_ID=… --dart-define=PISHIFT_CALLEE=…).
///
/// For a voice agent, ask for the token with `"agent": "support"` and pick
/// "Voice agent" under "Open as".
///
/// For the live, audio room and meeting kits, pick one under "Open as" and
/// paste the `join` your backend got (POST /api/v1/lives/{id}/join,
/// /audio-rooms/{id}/join or /meetings/{id}/join), or give the URL of your
/// backend that answers that join (--dart-define=PISHIFT_BACKEND=…).
void main() => runApp(const ExampleApp());

const _defaultUrl = String.fromEnvironment('PISHIFT_URL');
const _defaultToken = String.fromEnvironment('PISHIFT_TOKEN');
const _defaultApi = String.fromEnvironment('PISHIFT_API', defaultValue: 'https://api.live.pishift.co');
const _defaultCallId = String.fromEnvironment('PISHIFT_CALL_ID');
const _defaultCallee = String.fromEnvironment('PISHIFT_CALLEE');
const _defaultBackend = String.fromEnvironment('PISHIFT_BACKEND');

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PiShift Live',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF2563EB), useMaterial3: true),
    darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF2563EB), brightness: Brightness.dark, useMaterial3: true),
    home: const JoinScreen(),
  );
}

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _url = TextEditingController(text: _defaultUrl);
  final _token = TextEditingController(text: _defaultToken);
  final _api = TextEditingController(text: _defaultApi);
  bool _microphone = true;
  bool _camera = true;
  final _callId = TextEditingController(text: _defaultCallId);
  final _callee = TextEditingController(text: _defaultCallee);
  final _backend = TextEditingController(text: _defaultBackend);
  late KitMode _mode = _defaultCallId != '' ? KitMode.call : KitMode.room;
  bool get _asCall => _mode == KitMode.call;
  bool _arabic = false;
  bool _joining = false;
  String? _error;

  // Incoming calls would be answered through your backend; this example only places them.
  late final PiShiftCalls _calls = PiShiftCalls(answer: (_) async => null, decline: (_) async {});

  Future<void> _placeCall() async {
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final call = await _calls.place(
        callId: _callId.text.trim(),
        calleeName: _callee.text.trim().isEmpty ? 'Callee' : _callee.text.trim(),
        join: CallJoin(url: _url.text.trim(), token: _token.text.trim()),
        video: _camera,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => Directionality(
            textDirection: _arabic ? TextDirection.rtl : TextDirection.ltr,
            child: PiShiftCallScreen(
              call: call,
              texts: _arabic ? PiShiftCallTexts.arabic : null,
              onClose: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      );
      await call.hangUp();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not place the call: $e');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _openKit() async {
    setState(() {
      _joining = true;
      _error = null;
    });
    final api = Uri.parse(_api.text.trim());
    Future<JoinInfo> join([String? name]) =>
        fetchJoin(backendUrl: _backend.text.trim(), url: _url.text.trim(), token: _token.text.trim(), name: name);
    try {
      if (_mode == KitMode.meeting) {
        await openMeetingKit(context, join: join, apiUrl: api, arabic: _arabic);
      } else {
        final way = await join();
        if (!mounted) return;
        if (_mode == KitMode.agent) {
          return await openAgent(context, join: way, apiUrl: api, microphone: _microphone, arabic: _arabic);
        }
        await openStageKit(
          context,
          mode: _mode,
          join: way,
          apiUrl: api,
          microphone: _microphone,
          camera: _camera,
          arabic: _arabic,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open: $e');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _join() async {
    setState(() {
      _joining = true;
      _error = null;
    });
    final room = PiShiftRoom(apiUrl: Uri.parse(_api.text.trim()));
    final failed = <String>[];
    final sub = room.events.listen((e) {
      if (e is MediaFailed) failed.add(e.source);
    });
    try {
      await room.join(_url.text.trim(), _token.text.trim(), microphone: _microphone, camera: _camera);
      await sub.cancel();
      if (!mounted) return;
      if (failed.isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Joined without the ${failed.join(' and ')}')));
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RoomScreen(room: room)));
    } catch (e) {
      await sub.cancel();
      await room.dispose();
      setState(() => _error = 'Could not join: $e');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Join a room')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _url,
            decoration: const InputDecoration(labelText: 'Server URL', hintText: 'wss://…'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            decoration: const InputDecoration(labelText: 'Token'),
            maxLines: 3,
            minLines: 1,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _api,
            decoration: const InputDecoration(labelText: 'PiShift Live API (for quality reports)'),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Microphone on'),
            value: _microphone,
            onChanged: (v) => setState(() => _microphone = v),
          ),
          SwitchListTile(title: const Text('Camera on'), value: _camera, onChanged: (v) => setState(() => _camera = v)),
          DropdownButtonFormField<KitMode>(
            key: const Key('mode'),
            initialValue: _mode,
            decoration: const InputDecoration(labelText: 'Open as'),
            items: const [
              DropdownMenuItem(value: KitMode.room, child: Text('Room')),
              DropdownMenuItem(value: KitMode.call, child: Text('Call')),
              DropdownMenuItem(value: KitMode.live, child: Text('Live stream kit')),
              DropdownMenuItem(value: KitMode.audioRoom, child: Text('Audio room kit')),
              DropdownMenuItem(value: KitMode.meeting, child: Text('Meeting kit')),
              DropdownMenuItem(value: KitMode.agent, child: Text('Voice agent')),
            ],
            onChanged: (v) => setState(() => _mode = v ?? KitMode.room),
          ),
          if (_asCall) ...[
            TextField(
              controller: _callId,
              decoration: const InputDecoration(labelText: 'Call id'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _callee,
              decoration: const InputDecoration(labelText: 'Who you are calling'),
            ),
          ],
          if (_mode.index >= KitMode.live.index)
            TextField(
              key: const Key('backend'),
              controller: _backend,
              decoration: const InputDecoration(
                labelText: 'Backend join URL (optional)',
                helperText: 'Answers PiShift Live\'s join JSON; else the URL and token above are used',
              ),
            ),
          if (_mode != KitMode.room)
            SwitchListTile(
              title: const Text('Arabic (right to left)'),
              value: _arabic,
              onChanged: (v) => setState(() => _arabic = v),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('join'),
            onPressed: _joining ? null : (_asCall ? _placeCall : (_mode == KitMode.room ? _join : _openKit)),
            icon: _joining
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.login),
            label: Text(
              _joining
                  ? 'Joining…'
                  : switch (_mode) {
                      KitMode.room => 'Join room',
                      KitMode.call => 'Place call',
                      _ => 'Open',
                    },
            ),
          ),
        ],
      ),
    ),
  );
}

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.room});
  final PiShiftRoom room;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late List<LiveParticipant> _people = widget.room.currentParticipants;
  late LiveConnectionState _connection = widget.room.currentConnectionState;
  final List<StreamSubscription<Object?>> _subs = [];

  PiShiftRoom get room => widget.room;
  LiveParticipant? get _me => _people.where((p) => p.isLocal).firstOrNull;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(room.participants.listen((p) => setState(() => _people = p)))
      ..add(room.connectionState.listen((c) => setState(() => _connection = c)))
      ..add(room.events.listen(_onEvent));
  }

  void _onEvent(LiveEvent event) {
    final message = switch (event) {
      ParticipantJoined(:final participant) => '${participant.displayName} joined',
      ParticipantLeft(:final participant) => '${participant.displayName} left',
      Reconnected(:final reconnects) => 'Reconnected ($reconnects)',
      Disconnected(:final reason) => 'Left the room: ${reason.name}',
      MediaFailed(:final source) => 'Could not start the $source',
      _ => null,
    };
    if (message != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
    }
    if (event is Disconnected && event.reason != LiveDisconnectReason.left && mounted) Navigator.of(context).pop();
  }

  Future<void> _leave() async {
    await room.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_people.length} in the room'),
        automaticallyImplyLeading: false,
        bottom: _connection == LiveConnectionState.reconnecting
            ? PreferredSize(
                preferredSize: const Size.fromHeight(28),
                child: Container(
                  key: const Key('reconnecting'),
                  width: double.infinity,
                  color: Colors.amber.shade700,
                  padding: const EdgeInsets.all(4),
                  child: const Text('Reconnecting…', textAlign: TextAlign.center),
                ),
              )
            : null,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, size) {
            final columns = size.maxWidth > 700 ? 3 : (_people.length > 1 ? 2 : 1);
            return GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 3 / 4,
              ),
              itemCount: _people.length,
              itemBuilder: (_, i) => ParticipantTile(participant: _people[i]),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (me?.canPublish ?? false) ...[
                _Control(
                  key: const Key('mic'),
                  icon: me?.microphoneEnabled ?? false ? Icons.mic : Icons.mic_off,
                  label: me?.microphoneEnabled ?? false ? 'Mute' : 'Unmute',
                  onPressed: () => room.setMicrophone(!(me?.microphoneEnabled ?? false)),
                ),
                _Control(
                  key: const Key('camera'),
                  icon: me?.cameraEnabled ?? false ? Icons.videocam : Icons.videocam_off,
                  label: me?.cameraEnabled ?? false ? 'Stop video' : 'Start video',
                  onPressed: () => room.setCamera(!(me?.cameraEnabled ?? false)),
                ),
                _Control(icon: Icons.cameraswitch, label: 'Flip', onPressed: room.switchCamera),
              ],
              _Control(
                icon: room.speakerOn ? Icons.volume_up : Icons.phone_in_talk,
                label: room.speakerOn ? 'Speaker' : 'Earpiece',
                onPressed: () async {
                  await room.setSpeakerOn(!room.speakerOn);
                  setState(() {});
                },
              ),
              _Control(key: const Key('leave'), icon: Icons.call_end, label: 'Leave', danger: true, onPressed: _leave),
            ],
          ),
        ),
      ),
    );
  }
}

class _Control extends StatelessWidget {
  const _Control({super.key, required this.icon, required this.label, required this.onPressed, this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: label,
          onPressed: onPressed,
          icon: Icon(icon),
          style: danger ? IconButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError) : null,
        ),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class ParticipantTile extends StatelessWidget {
  const ParticipantTile({super.key, required this.participant});
  final LiveParticipant participant;

  @override
  Widget build(BuildContext context) {
    final p = participant;
    final scheme = Theme.of(context).colorScheme;
    final track = p.screenShareTrack ?? p.cameraTrack;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.isSpeaking ? scheme.primary : Colors.transparent, width: 3),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (track != null)
            VideoTrackRenderer(track, fit: VideoViewFit.cover)
          else
            Center(
              child: CircleAvatar(
                radius: 32,
                child: Text(p.displayName.characters.first.toUpperCase(), style: const TextStyle(fontSize: 28)),
              ),
            ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Row(
              children: [
                Icon(
                  p.microphoneEnabled ? Icons.mic : Icons.mic_off,
                  size: 16,
                  color: p.microphoneEnabled ? null : scheme.error,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${p.displayName}${p.isLocal ? ' (you)' : ''}${p.role != null ? ' · ${p.role}' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, shadows: [Shadow(blurRadius: 4)]),
                  ),
                ),
                _QualityDot(p.connectionQuality),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QualityDot extends StatelessWidget {
  const _QualityDot(this.quality);
  final LiveConnectionQuality quality;

  @override
  Widget build(BuildContext context) {
    final color = switch (quality) {
      LiveConnectionQuality.excellent || LiveConnectionQuality.good => Colors.green,
      LiveConnectionQuality.poor => Colors.orange,
      LiveConnectionQuality.lost => Colors.red,
      LiveConnectionQuality.unknown => Colors.grey,
    };
    return Tooltip(
      message: 'Connection: ${quality.name}',
      child: Icon(Icons.circle, size: 10, color: color),
    );
  }
}
