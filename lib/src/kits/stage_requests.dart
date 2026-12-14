import 'package:flutter/material.dart';

import '../stage/stage.dart';
import 'kit_theme.dart';
import 'kit_widgets.dart';

/// Something a host can do for one person: a button in the requests list.
@immutable
class StageRequestAction {
  const StageRequestAction(this.label, this.run, {this.filled = false, this.danger = false});

  final String label;
  final Future<void> Function(StageMember member) run;
  final bool filled;
  final bool danger;
}

/// For hosts: raised hands in the order they went up, then pending
/// invitations and who is on stage, each with the host's buttons.
class StageRequestList extends StatelessWidget {
  const StageRequestList({
    super.key,
    required this.stage,
    required this.title,
    required this.emptyText,
    required this.theme,
    required this.avatar,
    required this.onAction,
    this.handActions = const [],
    this.invitedActions = const [],
    this.onStageActions = const [],
    this.invitedLabel = '',
    this.onStageLabel = '',
  });

  final StageState stage;
  final String title;
  final String emptyText;
  final ResolvedKitTheme theme;
  final KitAvatarBuilder avatar;

  /// Runs a button's action (so the screen can report failures).
  final void Function(StageRequestAction action, StageMember member) onAction;
  final List<StageRequestAction> handActions;
  final List<StageRequestAction> invitedActions;
  final List<StageRequestAction> onStageActions;
  final String invitedLabel;
  final String onStageLabel;

  @override
  Widget build(BuildContext context) {
    final hands = stage.hands.where((m) => !m.isLocal).toList();
    final invited = stage.invited.where((m) => !m.isLocal).toList();
    final up = stage.onStage.where((m) => !m.isLocal).toList();

    Widget row(StageMember m, List<StageRequestAction> actions, String? note) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              avatar(context, m.displayName, 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.displayName, style: theme.bodyStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (note != null) Text(note, style: theme.mutedStyle),
                  ],
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 48, top: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final a in actions)
                    KitTextButton(
                      label: a.label,
                      onPressed: () => onAction(a, m),
                      theme: theme,
                      filled: a.filled,
                      danger: a.danger,
                    ),
                ],
              ),
            ),
        ],
      ),
    );

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Semantics(header: true, child: Text(title, style: theme.titleStyle.copyWith(fontSize: 18))),
        const SizedBox(height: 8),
        if (hands.isEmpty) Text(emptyText, style: theme.mutedStyle),
        for (final m in hands) row(m, handActions, null),
        for (final m in invited) row(m, invitedActions, invitedLabel),
        for (final m in up) row(m, onStageActions, onStageLabel),
      ],
    );
  }
}

/// Opens [StageRequestList] in a bottom sheet that follows [states].
Future<void> showStageRequests({
  required BuildContext context,
  required ResolvedKitTheme theme,
  required StageState initial,
  required Stream<StageState> states,
  required StageRequestList Function(StageState stage) builder,
}) => showKitSheet(
  context: context,
  theme: theme,
  builder: (context) => StreamBuilder<StageState>(
    stream: states,
    initialData: initial,
    builder: (context, snapshot) => builder(snapshot.data ?? initial),
  ),
);
