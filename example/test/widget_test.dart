import 'package:flutter_test/flutter_test.dart';
import 'package:pishift_live/pishift_live.dart';
import 'package:pishift_live_example/main.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('the join screen shows the fields and the join button', (tester) async {
    await tester.pumpWidget(const ExampleApp());

    expect(find.text('Join a room'), findsOneWidget);
    expect(find.byKey(const Key('join')), findsOneWidget);
  });

  testWidgets('a tile shows the name, role and muted microphone', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ParticipantTile(
            participant: LiveParticipant(identity: 'u1', name: 'Amina', role: 'host'),
          ),
        ),
      ),
    );

    expect(find.text('Amina · host'), findsOneWidget);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
  });

  testWidgets('the kits can be picked; they take a backend join URL', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.byKey(const Key('backend')), findsNothing);

    await tester.tap(find.byKey(const Key('mode')));
    await tester.pumpAndSettle();
    expect(find.text('Live stream kit'), findsOneWidget);
    expect(find.text('Audio room kit'), findsOneWidget);
    await tester.tap(find.text('Meeting kit').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('backend')), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
  });
}
