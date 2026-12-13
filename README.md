# pishift_live

PiShift Live for Flutter. Join a room with one token and get plain values and streams for participants, speaking, microphone/camera state and the connection. Connection quality is sent to PiShift Live on its own, so every session in the console shows how good the call was. Built on the official [livekit_client](https://pub.dev/packages/livekit_client).

## Install

The package is in PiShift's private GitHub:

```yaml
dependencies:
  pishift_live:
    git:
      url: https://github.com/PiShift/pishift-live-flutter
      ref: v1.0.0
```

### iOS

`ios/Runner/Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>The camera is used to share your video in the room.</string>
<key>NSMicrophoneUsageDescription</key>
<string>The microphone is used to talk in the room.</string>
<key>UIBackgroundModes</key>
<array><string>audio</string></array>
```

Minimum iOS 15.

### Android

`android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
```

`minSdk` 24.

## Use

Your backend asks PiShift Live for a token (`POST /api/v1/tokens`, or `tokens.create` in the PHP and Node libraries) and gives the app `url` and `token`. Never put the API key in the app.

```dart
import 'package:pishift_live/pishift_live.dart';

final room = PiShiftRoom();

await room.join(url, token, microphone: true, camera: true);

room.participants.listen((people) => setState(() => this.people = people));
room.activeSpeakers.listen((identities) => /* highlight */);
room.connectionState.listen((state) => /* show "Reconnecting…" */);
room.events.listen((event) {
  switch (event) {
    case ParticipantJoined(:final participant): print('${participant.displayName} joined');
    case MediaFailed(:final source): print('Could not start the $source');
    case Reconnected(:final reconnects): print('Back after $reconnects reconnects');
    case Disconnected(:final reason): print('Left: $reason');
    default:
  }
});

await room.setMicrophone(false);
await room.setCamera(true);
await room.switchCamera();
await room.setSpeakerOn(false); // earpiece
await room.sendData(utf8.encode('{"type":"hand"}'), topic: 'hand');

await room.leave(); // or room.dispose() when the screen goes away
```

Each `LiveParticipant` has `identity`, `displayName`, `role` (the project role in the token), `isLocal`, `isSpeaking`, `microphoneEnabled`, `cameraEnabled`, `screenShareEnabled`, `canPublish`, `connectionQuality` and the video tracks:

```dart
participant.cameraTrack != null
    ? VideoTrackRenderer(participant.cameraTrack!, fit: VideoViewFit.cover)
    : CircleAvatar(child: Text(participant.displayName[0]));
```

### Behaviour

- **Missing camera, refused permission, or a role that cannot publish:** the room stays joined, and `events` gets `MediaFailed`. `setMicrophone(true)` and `setCamera(true)` throw `PublishNotAllowedException` for roles without publish rights.
- **Network drops:** the state goes to `reconnecting`, LiveKit reconnects, then `Reconnected` reports the count. Reconnects are also sent to PiShift Live with the quality reports.
- **Quality:** every 5 s the SDK reads WebRTC stats (round trip, jitter, loss, bitrate, and whether the call goes direct over UDP/TCP or through TURN). Every 10 s it sends them to `POST /api/v1/quality`, signed with the participant token. Failed sends are retried with the next batch (30 samples at most). Turn it off with `PiShiftRoom(reportQuality: false)`. Point it at another server with `apiUrl`.
- `room.liveKitRoom` gives the underlying LiveKit `Room` for anything else.

## Calls

`PiShiftCalls` rings people with the phone's own call screen, even when your app is closed: **CallKit** on iOS (from a PushKit VoIP push) and a **full-screen incoming-call notification** on Android (from an FCM data push). When someone answers, your backend accepts the call, the SDK joins the call room, and you get a `PiShiftCall` to show.

How a call flows:

1. Your backend starts the call (`POST /api/v1/calls`, or `calls.start` in the PHP and Node libraries) and gives the caller's app its `join`.
2. PiShift Live sends your backend the `call.ringing` webhook with a ready `push`. Your backend sends `push.apns` to the callees' iPhones (VoIP push, to your `.voip` topic) and `push.fcm` to their Android phones.
3. The phone rings. Answer → your `answer` callback asks your backend to accept → the SDK joins the room. Decline → your `decline` callback.
4. When the other side hangs up, declines, or the call is missed, the SDK leaves the room and closes the system call UI. Accepted elsewhere, cancelled and missed pushes stop the ringing on other devices.

```dart
final calls = PiShiftCalls(
  answer: (push) async => CallJoin.fromJson(await api.post('/calls/${push.callId}/accept')),
  decline: (push) => api.post('/calls/${push.callId}/decline'),
  hangUp: (call) => api.post('/calls/${call.callId}/end'),
  style: const IncomingCallStyle(appName: 'My App', acceptText: 'ردّ', declineText: 'رفض'),
);
await calls.start(); // early: picks up a call answered while the app was closed

// Once the user is signed in and the app is on screen: a call answered on the
// lock screen cannot show the microphone prompt, so ask before the first call.
await PiShiftCalls.requestPermissions(); // camera: true if you make video calls

calls.calls.listen((call) {
  navigator.push(MaterialPageRoute(builder: (_) => CallScreen(call)));
});

// iOS: register the VoIP token with your backend (FCM token on Android).
final voipToken = await calls.voipToken();
calls.voipTokenChanges.listen(api.saveVoipToken);

// Placing a call: start it on your backend, then
final call = await calls.place(callId: started.id, calleeName: 'Yacine', join: started.join); // the UUID comes from the id
```

`PiShiftCall` gives you `room` (participants, video tracks), `status` / `statusChanges` (ringing, connecting, connected, ended), `ended` (a `CallEnd` with the state and reason), `hangUp()`, `setMuted()`, `setSpeakerOn()`, `audioOutputs()` and `selectAudioOutput()` (Android; on iOS the system routes audio, and a connected bluetooth headset wins).

If the microphone still cannot start in a call (the permission was never given), the call goes on and `microphoneFailed` / `microphoneFailedChanges` say so; `retryMicrophone()` tries again. `PiShiftCallScreen` shows "Your microphone is off. Tap to turn it on." and retries by itself when the app comes back on screen.

`hangUp()` calls your `hangUp` callback first (waiting at most 3 seconds), then leaves the room, so PiShift Live records who ended the call.

### Call screens

`PiShiftCallScreen` is a ready-made call screen for a `PiShiftCall`: ringing (for a call you placed), in-call voice and video (mute, speaker, camera, switch camera, end), and how the call ended (declined, busy, no answer, cancelled, failed, connection lost, or ended with its length). It closes itself with `onClose` a moment after the call is over.

```dart
calls.calls.listen((call) {
  navigator.push(MaterialPageRoute(
    builder: (context) => PiShiftCallScreen(call: call, onClose: () => Navigator.of(context).pop()),
  ));
});
```

- **Your colours and fonts:** set `PiShiftCallTheme` once in your theme (`ThemeData(extensions: [PiShiftCallTheme(backgroundColor: ..., endColor: ..., nameStyle: ...)])`) or pass `theme:`. Anything you leave out follows your app's theme on a dark call background. `avatarBuilder` shows your own pictures.
- **Your words:** texts follow the locale, with English and Arabic built in (`PiShiftCallTexts.arabic`). Pass `texts:` for other languages or wording: `const PiShiftCallTexts().copyWith(endCall: 'Hang up')`.
- **Right to left:** in an RTL `Directionality` the layout mirrors, including the controls and your camera preview.
- **Build your own:** the pieces (`OutgoingCallView`, `VoiceCallView`, `VideoCallView`, `CallEndedView`, `CallControl`, `CallAvatar`) are public.

Controls are labelled for screen readers and at least 48 points; the status (timer, connecting, reconnecting) is announced as it changes. Voice calls start on the earpiece, video calls on the loudspeaker.

### Android setup

Forward FCM messages, the background ones included:

```dart
@pragma('vm:entry-point')
Future<void> onBackgroundMessage(RemoteMessage message) async {
  await PiShiftCalls.handlePush(message.data, style: callStyle);
}

FirebaseMessaging.onBackgroundMessage(onBackgroundMessage);
FirebaseMessaging.onMessage.listen((m) => PiShiftCalls.handlePush(m.data, style: callStyle));
```

`android/app/src/main/AndroidManifest.xml` needs:

```xml
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_PHONE_CALL" />
```

On Android 13+ ask for the notification permission, and on Android 14+ check the full-screen permission (`FlutterCallkitIncoming.requestNotificationPermission`, `canUseFullScreenIntent`, `requestFullIntentPermission`). Send the FCM message as data-only with high priority: `push.fcm` already is.

### iOS setup

In Xcode, enable the **Push Notifications** capability and **Background Modes → Voice over IP** and **Remote notifications**. Then show CallKit from PushKit in `AppDelegate.swift`. iOS requires the call to be reported before the VoIP push handler returns, so this runs natively, before Flutter starts:

```swift
import Flutter
import PushKit
import UIKit
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate, PKPushRegistryDelegate {
  override func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let registry = PKPushRegistry(queue: .main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token)
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
  }

  func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload, for type: PKPushType, completion: @escaping () -> Void) {
    guard type == .voIP,
          let call = payload.dictionaryPayload["pishift"] as? [String: Any],
          let uuid = call["call_uuid"] as? String else {
      completion()
      return
    }
    let video = (call["video"] as? String) == "1"
    let data = flutter_callkit_incoming.Data(id: uuid, nameCaller: call["caller_name"] as? String ?? "", handle: call["caller"] as? String ?? "", type: video ? 1 : 0)
    data.appName = "My App"
    data.supportsVideo = video
    data.audioSessionMode = video ? "videoChat" : "voiceChat"
    data.extra = ["pishift_push": call] as NSDictionary
    if let expires = (call["ring_expires_at"] as? String).flatMap({ ISO8601DateFormatter().date(from: $0) }) {
      data.duration = max(1000, Int(expires.timeIntervalSinceNow * 1000))
    }
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.showCallkitIncoming(data, fromPushKit: true) {
      completion()
    }
  }
}
```

Stop-ringing pushes (`call.accepted`, `call.cancelled`, `call.missed`) arrive as regular background pushes: pass `message.data` (FCM on iOS) or the APNs `userInfo` to `PiShiftCalls.handlePush`.

## Example

`example/` is a small app: join with a URL and token, see everyone, and use mute, camera, flip, speaker and leave.

```bash
cd example
flutter run --dart-define=PISHIFT_URL=wss://… --dart-define=PISHIFT_TOKEN=… --dart-define=PISHIFT_API=https://api.live.pishift.co
```

## Development

Built and tested with Flutter 3.44 (CI pins 3.44.4). Flutter 3.47+ deprecates `package:flutter/material.dart` in the example app in favour of `material_ui`; the SDK itself uses no Material.


```bash
flutter analyze && flutter test
```

The state layer (`RoomStore`), the stats parser and the quality reporter are tested without LiveKit.
