import 'package:flutter/material.dart';

import '../kits/kit_theme.dart';
import '../models.dart';
import '../room.dart';
import 'agent_texts.dart';
import 'captions.dart';

/// What the room's voice agent is doing: on its way, listening, thinking or
/// speaking. Shows nothing once the agent has left.
class PiShiftAgentStatus extends StatefulWidget {
  const PiShiftAgentStatus({super.key, required this.room, this.texts, this.theme});

  final PiShiftRoom room;
  final PiShiftAgentTexts? texts;
  final PiShiftKitTheme? theme;

  @override
  State<PiShiftAgentStatus> createState() => _PiShiftAgentStatusState();
}

class _PiShiftAgentStatusState extends State<PiShiftAgentStatus> {
  bool _came = false;

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftKitTheme.of(context, widget.theme);
    final texts = widget.texts ?? PiShiftAgentTexts.of(context);

    return StreamBuilder<List<LiveParticipant>>(
      stream: widget.room.participants,
      initialData: widget.room.currentParticipants,
      builder: (context, snapshot) {
        final agent = (snapshot.data ?? const []).where((p) => p.isAgent).firstOrNull;
        if (agent == null && _came) return const SizedBox.shrink();
        _came = _came || agent != null;

        final (label, color) = switch (agent?.agentState) {
          null || LiveAgentState.joining => (texts.joining, theme.mutedForegroundColor),
          LiveAgentState.listening => (texts.listening, theme.accentColor),
          LiveAgentState.thinking => (texts.thinking, theme.mutedForegroundColor),
          LiveAgentState.speaking => (texts.speaking, theme.speakingColor),
        };
        return Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: theme.labelStyle)),
            ],
          ),
        );
      },
    );
  }
}

/// Live captions of a conversation with a voice agent, newest at the bottom.
/// Scrolling up to read holds the place. Give it a height, for example with
/// an [Expanded].
class PiShiftCaptions extends StatelessWidget {
  const PiShiftCaptions({
    super.key,
    required this.room,
    this.texts,
    this.theme,
    this.padding = const EdgeInsets.all(16),
  });

  final PiShiftRoom room;
  final PiShiftAgentTexts? texts;
  final PiShiftKitTheme? theme;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = PiShiftKitTheme.of(context, this.theme);
    final texts = this.texts ?? PiShiftAgentTexts.of(context);

    return StreamBuilder<List<LiveCaption>>(
      stream: room.captions,
      initialData: room.currentCaptions,
      builder: (context, snapshot) {
        final captions = snapshot.data ?? const <LiveCaption>[];
        // Reversed, so the end stays in view while text grows
        return ListView.separated(
          reverse: true,
          padding: padding,
          itemCount: captions.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final caption = captions[captions.length - 1 - i];
            final person = room.currentParticipants.where((p) => p.identity == caption.identity).firstOrNull;
            return _CaptionLine(
              key: ValueKey((caption.id, caption.identity)),
              caption: caption,
              name: caption.isLocal ? texts.you : person?.displayName ?? '',
              theme: theme,
            );
          },
        );
      },
    );
  }
}

class _CaptionLine extends StatelessWidget {
  const _CaptionLine({super.key, required this.caption, required this.name, required this.theme});

  final LiveCaption caption;
  final String name;
  final ResolvedKitTheme theme;

  @override
  Widget build(BuildContext context) => Align(
    alignment: caption.isLocal ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
    child: FractionallySizedBox(
      widthFactor: 0.88,
      child: Column(
        crossAxisAlignment: caption.isLocal ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (name.isNotEmpty)
            Text(name, style: theme.labelStyle.copyWith(color: theme.mutedForegroundColor, fontSize: 12)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: caption.isLocal ? theme.controlColor : theme.surfaceColor,
              borderRadius: BorderRadius.circular(theme.tileRadius),
            ),
            // An Arabic sentence reads right to left in an English app too
            child: Text(caption.text, style: theme.bodyStyle, textDirection: _directionOf(caption.text)),
          ),
        ],
      ),
    ),
  );
}

final _firstLetter = RegExp(r'\p{L}', unicode: true);

TextDirection? _directionOf(String text) {
  final letter = _firstLetter.firstMatch(text)?[0];
  if (letter == null) return null;
  final code = letter.runes.first;
  final rightToLeft = (code >= 0x0590 && code <= 0x08FF) || (code >= 0xFB1D && code <= 0xFEFC);
  return rightToLeft ? TextDirection.rtl : TextDirection.ltr;
}
