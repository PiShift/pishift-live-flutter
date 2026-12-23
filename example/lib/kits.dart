import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pishift_live/pishift_live.dart';

/// Which ready-made screen the example opens.
enum KitMode { room, call, live, audioRoom, meeting, agent }

/// A way in: the `url` and `token` your backend got from PiShift Live.
typedef JoinInfo = ({String url, String token});

/// Gets a way in: from your backend when [backendUrl] is set (it is sent
/// `{"name": …}` and answers PiShift Live's join JSON, `{url, token}` or
/// `{join: {url, token}}`), else the pasted [url] and [token].
Future<JoinInfo> fetchJoin({
  required String backendUrl,
  required String url,
  required String token,
  String? name,
}) async {
  if (backendUrl.isEmpty) return (url: url, token: token);
  final response = await http.post(
    Uri.parse(backendUrl),
    headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
    body: jsonEncode({'name': ?name}),
  );
  if (response.statusCode >= 300) throw Exception('Backend answered ${response.statusCode}');
  final body = jsonDecode(response.body) as Map<String, dynamic>;
  final join = (body['join'] ?? body) as Map<String, dynamic>;
  return (url: join['url'] as String, token: join['token'] as String);
}

/// What a host button would ask your backend to do. Your app calls its own
/// backend here, which calls PiShift Live with its API key; the example only
/// says what it would send.
Future<void> Function(String) explain(BuildContext context, String what) => (identity) async {
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text('Your backend would call: $what for $identity')));
};

/// Joins a room for a live or an audio room and opens the kit's screen.
Future<void> openStageKit(
  BuildContext context, {
  required KitMode mode,
  required JoinInfo join,
  required Uri apiUrl,
  required bool microphone,
  required bool camera,
  required bool arabic,
}) async {
  final room = PiShiftRoom(apiUrl: apiUrl);
  await room.join(join.url, join.token, microphone: microphone, camera: camera && mode == KitMode.live);
  final stage = PiShiftStage(room: room, token: join.token, apiUrl: apiUrl);
  if (!context.mounted) return;

  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          body: mode == KitMode.live
              ? PiShiftLiveScreen(
                  room: room,
                  stage: stage,
                  texts: arabic ? PiShiftLiveTexts.arabic : null,
                  onLeave: () => Navigator.of(context).maybePop(),
                  // Moderation: hide messages with links.
                  onMessage: (m) => m.text.contains('http') ? null : m,
                  hostActions: PiShiftLiveHostActions(
                    onBringUp: explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/bring'),
                    onInvite: explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/invite'),
                    onSendBack: explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/send-back'),
                    onLowerHand: explain(context, 'DELETE /api/v1/rooms/{room}/stage/{identity}/hand'),
                    onEnd: () => explain(context, 'POST /api/v1/lives/{id}/end')('the live'),
                  ),
                )
              : PiShiftAudioRoomScreen(
                  room: room,
                  stage: stage,
                  texts: arabic ? PiShiftAudioRoomTexts.arabic : null,
                  onLeave: () => Navigator.of(context).maybePop(),
                  hostActions: PiShiftAudioRoomHostActions(
                    onBringUp: (id, seat) => explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/bring')(id),
                    onInvite: (id, seat) => explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/invite')(id),
                    onSendBack: explain(context, 'POST /api/v1/rooms/{room}/stage/{identity}/send-back'),
                    onMute: explain(context, 'POST /api/v1/audio-rooms/{id}/speakers/{identity}/mute'),
                    onLowerHand: explain(context, 'DELETE /api/v1/rooms/{room}/stage/{identity}/hand'),
                    onLockSeat: (seat, locked) => explain(
                      context,
                      '${locked ? 'POST' : 'DELETE'} /api/v1/rooms/{room}/stage/seats/$seat/lock',
                    )('seat $seat'),
                  ),
                ),
        ),
      ),
    ),
  );
  await stage.dispose();
  await room.dispose();
}

/// The meeting kit: pre-join, then the meeting (lobby included).
Future<void> openMeetingKit(
  BuildContext context, {
  required Future<JoinInfo> Function(String name) join,
  required Uri apiUrl,
  required bool arabic,
}) async {
  final direction = arabic ? TextDirection.rtl : TextDirection.ltr;
  final texts = arabic ? PiShiftMeetingTexts.arabic : null;
  final navigator = Navigator.of(context);

  await navigator.push(
    MaterialPageRoute<void>(
      builder: (context) => Directionality(
        textDirection: direction,
        child: PiShiftMeetingPreJoin(
          texts: texts,
          onJoin: (choices) async {
            final way = await join(choices.name);
            final room = PiShiftRoom(apiUrl: apiUrl);
            await room.join(way.url, way.token, microphone: choices.microphone, camera: choices.camera);
            await navigator.pushReplacement(
              MaterialPageRoute<void>(
                builder: (context) => Directionality(
                  textDirection: direction,
                  child: Scaffold(
                    body: PiShiftMeetingScreen(
                      room: room,
                      texts: texts,
                      startMicrophone: choices.microphone,
                      startCamera: choices.camera,
                      onLeave: () async {
                        await room.dispose();
                        navigator.maybePop();
                      },
                      hostActions: PiShiftMeetingHostActions(
                        onAdmit: explain(context, 'POST /api/v1/meetings/{id}/participants/{identity}/admit'),
                        onDeny: explain(context, 'POST /api/v1/meetings/{id}/participants/{identity}/deny'),
                        onMute: explain(context, 'POST /api/v1/meetings/{id}/participants/{identity}/mute'),
                        onRemove: explain(context, 'DELETE /api/v1/meetings/{id}/participants/{identity}'),
                        onMuteAll: () => explain(context, 'POST /api/v1/meetings/{id}/mute-all')('everyone'),
                        onEnd: () => explain(context, 'POST /api/v1/meetings/{id}/end')('the meeting'),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// A conversation with a voice agent: what it is doing, live captions, and
/// your microphone. The token was made with `"agent": "support"`.
Future<void> openAgent(
  BuildContext context, {
  required JoinInfo join,
  required Uri apiUrl,
  required bool microphone,
  required bool arabic,
}) async {
  final room = PiShiftRoom(apiUrl: apiUrl);
  await room.join(join.url, join.token, microphone: microphone);
  if (!context.mounted) return room.dispose();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: AgentScreen(room: room, texts: arabic ? PiShiftAgentTexts.arabic : const PiShiftAgentTexts()),
      ),
    ),
  );
  await room.dispose();
}

class AgentScreen extends StatelessWidget {
  const AgentScreen({super.key, required this.room, required this.texts});

  final PiShiftRoom room;
  final PiShiftAgentTexts texts;

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftKitTheme.of(context);
    return KitScaffold(
      theme: theme,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: PiShiftAgentStatus(room: room, texts: texts),
            ),
            Expanded(
              child: PiShiftCaptions(room: room, texts: texts),
            ),
            StreamBuilder<List<LiveParticipant>>(
              stream: room.participants,
              builder: (context, _) {
                final muted = room.localParticipant?.isMuted ?? true;
                return KitControlBar(
                  children: [
                    KitControl(
                      icon: muted ? Icons.mic_off : Icons.mic,
                      label: muted ? 'Unmute' : 'Mute',
                      active: muted,
                      theme: theme,
                      onPressed: () => room.setMicrophone(muted),
                    ),
                    KitControl(
                      icon: Icons.call_end,
                      label: 'End',
                      danger: true,
                      theme: theme,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
