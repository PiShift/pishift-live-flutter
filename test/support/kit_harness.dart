import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoLocalizations, DefaultCupertinoLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pishift_live/pishift_live.dart';

import 'fakes.dart';

/// A stage whose API answers what the test sets, and records the calls.
class FakeStageApi {
  final requests = <String>[];
  final answers = <String, Map<String, Object?>>{};

  PiShiftStage stageFor(KitRoom kit) => PiShiftStage(
    room: kit.room,
    token: 'participant-jwt',
    apiUrl: Uri.parse('https://api.live.test'),
    client: MockClient((request) async {
      final key = '${request.method} ${request.url.path}';
      requests.add(key);
      final answer = answers[key];
      if (answer != null) return http.Response(jsonEncode({'data': answer}), 200);
      if (key == 'GET /api/v1/stage') {
        return http.Response(
          jsonEncode({
            'data': {
              'room': 'r',
              'seats': null,
              'locked_seats': [],
              'sources': ['microphone', 'camera'],
            },
          }),
          200,
        );
      }
      return http.Response('{"error":{"code":"not_found","message":"No."}}', 404);
    }),
  );
}

Map<String, Object?> stageMember(String identity, {String status = 'audience', int? seat, String? hand}) => {
  'identity': identity,
  'status': status,
  'seat': seat,
  'hand_raised_at': hand,
  'invited_at': null,
  'on_stage_at': null,
};

/// Pumps, then lets real async run (the fake HTTP client and the mocked room).
Future<void> pumpAsync(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  await tester.pump();
}

/// A kit screen in an app, optionally right to left, small and with large text.
Widget kitApp(
  Widget screen, {
  TextDirection direction = TextDirection.ltr,
  ThemeData? theme,
  Size? size,
  double textScale = 1,
}) {
  Widget app = MaterialApp(
    theme: theme,
    home: Directionality(textDirection: direction, child: screen),
  );
  if (size != null || textScale != 1) {
    app = MediaQuery(
      data: MediaQueryData(size: size ?? const Size(800, 600), textScaler: TextScaler.linear(textScale)),
      child: app,
    );
  }
  return app;
}

/// Makes the test window a small phone (320x568).
void smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// English Material and widget localizations for any locale, to test kits
/// that pick their texts from the locale without flutter_localizations.
const anyLocaleDelegates = <LocalizationsDelegate<Object>>[_AnyMaterial(), _AnyWidgets(), _AnyCupertino()];

class _AnyCupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _AnyCupertino();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<CupertinoLocalizations> load(Locale locale) => DefaultCupertinoLocalizations.load(locale);
  @override
  bool shouldReload(_AnyCupertino old) => false;
}

class _AnyMaterial extends LocalizationsDelegate<MaterialLocalizations> {
  const _AnyMaterial();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<MaterialLocalizations> load(Locale locale) => DefaultMaterialLocalizations.load(locale);
  @override
  bool shouldReload(_AnyMaterial old) => false;
}

class _AnyWidgets extends LocalizationsDelegate<WidgetsLocalizations> {
  const _AnyWidgets();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<WidgetsLocalizations> load(Locale locale) => DefaultWidgetsLocalizations.load(locale);
  @override
  bool shouldReload(_AnyWidgets old) => false;
}
