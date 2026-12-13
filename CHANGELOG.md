## 1.1.0

- Calls: `PiShiftCalls` rings with CallKit (iOS, PushKit VoIP pushes) and Android's full-screen call notification (FCM data pushes), even with the app closed; answers and declines through your backend, then joins the call room.
- `PiShiftCall`: the call's room, status, `ended` (state and reason), hang up, mute, speaker and audio outputs. The system call UI closes when the other side hangs up, declines, or the call is missed.
- `CallPush.parse` reads PiShift Live call pushes; `PiShiftCalls.handlePush` shows or stops the ringing from any FCM handler, the background one included.

## 1.0.0

- `PiShiftRoom`: join/leave, microphone, camera, switch camera, speaker output, data messages.
- Streams for participants, active speakers, connection state and events (joined, left, media changed, media failed, reconnecting, reconnected, disconnected, data, room metadata).
- Joining never fails because of a missing camera, a refused permission or a role that cannot publish.
- Automatic quality reports to PiShift Live with the participant token, including reconnects.
