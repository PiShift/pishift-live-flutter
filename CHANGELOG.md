## 1.4.0

- Voice agents: `PiShiftAgentStatus` shows what the room's agent is doing and `PiShiftCaptions` shows live captions of both sides, in the kits' theme, in English and Arabic (`PiShiftAgentTexts`).
- `PiShiftRoom.agent`, `captions` and `currentCaptions` (`LiveCaption`); `LiveParticipant.isAgent` and `agentState`.
- The example app talks to a voice agent ("Open as").

## 1.3.0

- Stage: `PiShiftStage` follows the room's stage as streams (`handRaised`, `invitation`, `onStage`, `seat`, `hands`, `states` with `StageState`) from the participant attributes PiShift Live sets and `pishift.stage` messages, and raises or lowers your hand, answers invitations and leaves the stage with your participant token. Refusals throw `StageException` with the API's code.
- Chat: `PiShiftChat` over the room's data messages (topic `pishift.chat`), with an `onMessage` hook to hide or change messages.
- Live streaming kit: `PiShiftLiveScreen`. The host's camera, mute, flip, viewer count, requests to join and end; viewers watch, chat and ask to join; co-hosts show next to the host. Host buttons are callbacks for your backend (`PiShiftLiveHostActions`).
- Audio room kit: `PiShiftAudioRoomScreen`. Seats with speaking rings, muted, invited, empty and locked seats; listeners and raised hands; the host's seat menu (bring up, move back, mute, lock) through `PiShiftAudioRoomHostActions`; leave quietly.
- Meeting kit: `PiShiftMeetingPreJoin` (camera preview, microphone, camera, name) and `PiShiftMeetingScreen` (lobby until admitted, grid and speaker views, shared screen full view, participants panel with admit, deny, mute, remove and mute everyone through `PiShiftMeetingHostActions`, a notice when the host mutes you).
- All kits: `PiShiftKitTheme` (a theme extension), English and Arabic texts (`PiShiftLiveTexts`, `PiShiftAudioRoomTexts`, `PiShiftMeetingTexts`), right to left, small phones and large text.
- `LiveParticipant.canPublishData`, `canSubscribe`, `publishSources` and `mayPublish(source)`; `PiShiftRoom.setScreenShare`.
- The example app opens the three kits with a pasted URL and token or a backend join URL.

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
