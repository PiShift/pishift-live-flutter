/// PiShift Live for Flutter: join a room with one token and get plain
/// objects and streams for participants, speaking, media and connection state.
/// Connection quality is reported to PiShift Live on its own.
///
/// Ready-made screens: [PiShiftLiveScreen] (live streaming),
/// [PiShiftAudioRoomScreen] (audio rooms) and [PiShiftMeetingScreen]
/// (meetings), on top of [PiShiftStage] and [PiShiftChat].
///
/// A conversation with a voice agent: [PiShiftAgentStatus] and
/// [PiShiftCaptions], or [PiShiftRoom.agent] and [PiShiftRoom.captions].
///
/// Calls ring with the phone's own call screen (CallKit, Android's full-screen
/// call notification) through [PiShiftCalls].
library;

export 'package:livekit_client/livekit_client.dart'
    show VideoTrackRenderer, VideoTrack, VideoViewFit, VideoViewMirrorMode;

export 'src/agent/agent_texts.dart';
export 'src/agent/agent_widgets.dart';
export 'src/agent/captions.dart' show LiveCaption;
export 'src/calls/call.dart';
export 'src/chat.dart';
export 'src/calls/call_push.dart';
export 'src/calls/calls.dart';
export 'src/calls/ui/call_screen.dart';
export 'src/calls/ui/call_texts.dart';
export 'src/calls/ui/call_theme.dart';
export 'src/calls/native_call_ui.dart'
    show
        IncomingCallStyle,
        NativeCallUi,
        PluginCallUi,
        NativeCall,
        NativeCallAction,
        NativeCallAccepted,
        NativeCallDeclined,
        NativeCallEnded,
        NativeCallTimedOut,
        NativeCallMuteToggled,
        VoipTokenUpdated;
export 'src/kits/audio/audio_room_screen.dart';
export 'src/kits/audio/audio_room_texts.dart';
export 'src/kits/kit_theme.dart';
export 'src/kits/kit_widgets.dart' hide KitRoomWatcher;
export 'src/kits/stage_requests.dart';
export 'src/kits/live/live_screen.dart';
export 'src/kits/live/live_texts.dart';
export 'src/kits/meeting/meeting_prejoin.dart';
export 'src/kits/meeting/meeting_screen.dart';
export 'src/kits/meeting/meeting_texts.dart';
export 'src/models.dart';
export 'src/quality.dart' show QualitySample, QualityReporter, QualityStatsParser, QualityReportException, StatsEntry;
export 'src/room.dart';
export 'src/room_store.dart';
export 'src/stage/stage.dart';
