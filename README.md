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
