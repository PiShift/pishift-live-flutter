import 'package:flutter/widgets.dart';

/// Every word the voice agent widgets show. English and Arabic come built
/// in; pass your own (or `copyWith` one) for other languages or wording.
@immutable
class PiShiftAgentTexts {
  const PiShiftAgentTexts({
    this.you = 'You',
    this.joining = 'Connecting…',
    this.listening = 'Listening',
    this.thinking = 'Thinking…',
    this.speaking = 'Speaking',
  });

  /// Arabic.
  static const arabic = PiShiftAgentTexts(
    you: 'أنت',
    joining: 'جارٍ الاتصال…',
    listening: 'يستمع',
    thinking: 'يفكر…',
    speaking: 'يتحدث',
  );

  /// Your own words, over an agent's captions.
  final String you;

  /// The agent is on its way.
  final String joining;
  final String listening;
  final String thinking;
  final String speaking;

  /// Arabic in Arabic apps, English otherwise.
  static PiShiftAgentTexts of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? arabic : const PiShiftAgentTexts();

  PiShiftAgentTexts copyWith({String? you, String? joining, String? listening, String? thinking, String? speaking}) =>
      PiShiftAgentTexts(
        you: you ?? this.you,
        joining: joining ?? this.joining,
        listening: listening ?? this.listening,
        thinking: thinking ?? this.thinking,
        speaking: speaking ?? this.speaking,
      );
}
