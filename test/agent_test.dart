import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pishift_live/pishift_live.dart';
import 'package:pishift_live/src/agent/captions.dart';

import 'support/fakes.dart';
import 'support/kit_harness.dart';

LiveParticipant agent([String? state]) =>
    LiveParticipant(identity: 'agent-1', name: 'Aicha', isAgent: true, attributes: {'lk.agent.state': ?state});

void main() {
  test('an agent says what it is doing; a person claiming to be one does not', () {
    expect(
      [
        for (final s in [null, 'initializing', 'idle', 'listening', 'thinking', 'speaking']) agent(s).agentState,
      ],
      [
        LiveAgentState.joining,
        LiveAgentState.joining,
        LiveAgentState.listening,
        LiveAgentState.listening,
        LiveAgentState.thinking,
        LiveAgentState.speaking,
      ],
    );
    const person = LiveParticipant(identity: 'me', attributes: {'lk.agent.state': 'speaking'});
    expect(person.agentState, isNull);
    expect(agent('speaking').copyWith(isSpeaking: true).isAgent, isTrue);
  });

  group('captions', () {
    test('an agent\'s words grow, then are final', () {
      final log = CaptionLog();
      log.add(segment: 's1', stream: 'a', identity: 'agent-1', text: 'مرحبا ');
      log.add(segment: 's1', stream: 'a', identity: 'agent-1', text: 'بيك');
      expect(log.captions, const [LiveCaption(id: 's1', identity: 'agent-1', text: 'مرحبا بيك')]);
      expect(log.finish('s1', 'agent-1'), isTrue);
      expect(log.finish('s1', 'agent-1'), isFalse);
      expect(log.captions.single.isFinal, isTrue);
    });

    test('a person\'s words are replaced as the agent hears more', () {
      final log = CaptionLog();
      log.add(segment: 's1', stream: 'a', identity: 'me', text: 'وين', isLocal: true);
      log.add(segment: 's1', stream: 'b', identity: 'me', text: 'وين طلبي؟', isLocal: true);
      expect(log.captions.single.text, 'وين طلبي؟');
      expect(log.captions.single.isLocal, isTrue);
    });

    test('two people\'s segments stay apart, in order, and old ones go', () {
      final log = CaptionLog(maxCaptions: 2);
      log.add(segment: 's1', stream: 'a', identity: 'agent-1', text: '1');
      log.add(segment: 's1', stream: 'b', identity: 'me', text: '2');
      log.add(segment: 's2', stream: 'c', identity: 'agent-1', text: '3');
      expect(log.captions.map((c) => c.text), ['2', '3']);
      log.clear();
      expect(log.captions, isEmpty);
    });
  });

  testWidgets('the status follows the agent and goes when it leaves', (tester) async {
    final me = person('me', local: true);
    final kit = KitRoom([me]);
    await tester.pumpWidget(kitApp(Scaffold(body: PiShiftAgentStatus(room: kit.room))));
    expect(find.text('Connecting…'), findsOneWidget);

    for (final (state, text) in [('listening', 'Listening'), ('thinking', 'Thinking…'), ('speaking', 'Speaking')]) {
      kit.set([me, agent(state)]);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }

    kit.set([me]);
    await tester.pumpAndSettle();
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('captions show who said what and keep up with the words', (tester) async {
    final kit = KitRoom([person('me', local: true), agent('speaking')]);
    await tester.pumpWidget(kitApp(Scaffold(body: PiShiftCaptions(room: kit.room))));

    const mine = LiveCaption(id: '1', identity: 'me', text: 'وين طلبي؟', isLocal: true, isFinal: true);
    kit.captions.add(const [mine, LiveCaption(id: '2', identity: 'agent-1', text: 'Your order')]);
    await tester.pump();
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Aicha'), findsOneWidget);
    expect(tester.widget<Text>(find.text('وين طلبي؟')).textDirection, TextDirection.rtl);
    expect(tester.widget<Text>(find.text('Your order')).textDirection, TextDirection.ltr);

    kit.captions.add(const [mine, LiveCaption(id: '2', identity: 'agent-1', text: 'Your order is near.')]);
    await tester.pump();
    await tester.pump();
    expect(find.text('Your order is near.'), findsOneWidget);
    expect(find.text('Your order'), findsNothing);
  });

  testWidgets('both fit a small phone with large Arabic text', (tester) async {
    smallPhone(tester);
    final kit = KitRoom([person('me', local: true), agent('thinking')]);
    await tester.pumpWidget(
      kitApp(
        Scaffold(
          body: Column(
            children: [
              PiShiftAgentStatus(room: kit.room, texts: PiShiftAgentTexts.arabic),
              Expanded(
                child: PiShiftCaptions(room: kit.room, texts: PiShiftAgentTexts.arabic),
              ),
            ],
          ),
        ),
        direction: TextDirection.rtl,
        size: const Size(320, 568),
        textScale: 2,
      ),
    );
    kit.captions.add([
      for (var i = 0; i < 30; i++)
        LiveCaption(
          id: '$i',
          identity: i.isEven ? 'me' : 'agent-1',
          text: 'سعر التوصيل داخل نواكشوط هو مية أوقية $i',
          isLocal: i.isEven,
        ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('يفكر…'), findsOneWidget);
    expect(find.textContaining('أوقية 29'), findsOneWidget); // the newest is in view
    expect(tester.takeException(), isNull);
  });
}
