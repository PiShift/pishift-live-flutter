## 1.0.0

- `PiShiftRoom`: join/leave, microphone, camera, switch camera, speaker output, data messages.
- Streams for participants, active speakers, connection state and events (joined, left, media changed, media failed, reconnecting, reconnected, disconnected, data, room metadata).
- Joining never fails because of a missing camera, a refused permission or a role that cannot publish.
- Automatic quality reports to PiShift Live with the participant token, including reconnects.
