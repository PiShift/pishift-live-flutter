## 1.2.1

- iOS: a call you placed no longer ends the moment the other side answers. Marking the outgoing call connected made the CallKit plugin report an "answer", which the SDK treated as an unknown incoming call and ended.
- `PiShiftCalls.requestPermissions()` asks for the microphone (and camera) while the app is on screen, before the first call.
- `PiShiftCall.microphoneFailed`, `microphoneFailedChanges` and `retryMicrophone()`: a call whose microphone could not start says so instead of staying silent. `PiShiftCallScreen` shows a banner to turn it on and retries when the app comes back on screen; unmuting retries too.
- `hangUp()` tells your backend before leaving the room, so the call ends as hung up by you rather than "everyone left".

## 1.2.0

- Call screens: `PiShiftCallScreen` (ringing, in-call voice and video, ended), themeable with `PiShiftCallTheme` (a theme extension) and `PiShiftCallTexts` (English and Arabic built in), mirrored in right-to-left languages. Its views and controls are public to build your own.
- `PiShiftCall.setCamera` and `switchCamera`; voice calls start on the earpiece, video calls on the loudspeaker.
- `PiShiftCalls.uuidFor(callId)`; `place` works the call's UUID out when none is given.
- The example app places calls with the call screens ("Join as a call").

## 1.1.0

- Calls: `PiShiftCalls` rings with CallKit (iOS, PushKit VoIP pushes) and Android's full-screen call notification (FCM data pushes), even with the app closed; answers and declines through your backend, then joins the call room.
- `PiShiftCall`: the call's room, status, `ended` (state and reason), hang up, mute, speaker and audio outputs. The system call UI closes when the other side hangs up, declines, or the call is missed.
- `CallPush.parse` reads PiShift Live call pushes; `PiShiftCalls.handlePush` shows or stops the ringing from any FCM handler, the background one included.

## 1.0.0

- `PiShiftRoom`: join/leave, microphone, camera, switch camera, speaker output, data messages.
- Streams for participants, active speakers, connection state and events (joined, left, media changed, media failed, reconnecting, reconnected, disconnected, data, room metadata).
- Joining never fails because of a missing camera, a refused permission or a role that cannot publish.
- Automatic quality reports to PiShift Live with the participant token, including reconnects.
