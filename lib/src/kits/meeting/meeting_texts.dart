import 'package:flutter/widgets.dart';

/// Every word the meeting kit shows. English and Arabic come built in; pass
/// your own (or `copyWith` one) for other languages or wording.
@immutable
class PiShiftMeetingTexts {
  const PiShiftMeetingTexts({
    this.readyToJoin = 'Ready to join?',
    this.yourName = 'Your name',
    this.join = 'Join',
    this.joining = 'Joining…',
    this.joinFailed = 'Could not join. Try again.',
    this.cameraOffLabel = 'Camera off',
    this.mute = 'Mute',
    this.unmute = 'Unmute',
    this.cameraOn = 'Turn camera on',
    this.cameraOff = 'Turn camera off',
    this.switchCamera = 'Flip camera',
    this.shareScreen = 'Share screen',
    this.stopSharing = 'Stop sharing',
    this.isSharing = _isSharing,
    this.lobbyTitle = 'Waiting to be let in',
    this.lobbyBody = 'The host will let you in soon. Stay on this screen.',
    this.leave = 'Leave',
    this.endForAll = 'End for everyone',
    this.endQuestion = 'End the meeting for everyone?',
    this.cancel = 'Cancel',
    this.participants = 'Participants',
    this.inMeeting = _inMeeting,
    this.waiting = 'Waiting in the lobby',
    this.admit = 'Admit',
    this.deny = 'Deny',
    this.muteParticipant = 'Mute',
    this.remove = 'Remove',
    this.muteAll = 'Mute everyone',
    this.mutedByHost = 'The host muted you. Tap to unmute.',
    this.gridView = 'Grid view',
    this.speakerView = 'Speaker view',
    this.host = 'Host',
    this.you = 'You',
    this.reconnecting = 'Reconnecting…',
    this.meetingEnded = 'The meeting has ended.',
    this.left = 'You left the meeting.',
    this.removed = 'You were removed from the meeting.',
    this.denied = 'The host did not let you in.',
    this.connectionLost = 'Connection lost.',
    this.close = 'Close',
    this.actionFailed = 'That did not work. Try again.',
  });

  /// Arabic.
  static const arabic = PiShiftMeetingTexts(
    readyToJoin: 'هل أنت مستعد للانضمام؟',
    yourName: 'اسمك',
    join: 'انضمام',
    joining: 'جارٍ الانضمام…',
    joinFailed: 'تعذّر الانضمام. حاول مرة أخرى.',
    cameraOffLabel: 'الكاميرا متوقفة',
    mute: 'كتم الصوت',
    unmute: 'إلغاء الكتم',
    cameraOn: 'تشغيل الكاميرا',
    cameraOff: 'إيقاف الكاميرا',
    switchCamera: 'تبديل الكاميرا',
    shareScreen: 'مشاركة الشاشة',
    stopSharing: 'إيقاف المشاركة',
    isSharing: _isSharingAr,
    lobbyTitle: 'في انتظار السماح بالدخول',
    lobbyBody: 'سيسمح لك المضيف بالدخول قريبًا. ابقَ في هذه الشاشة.',
    leave: 'مغادرة',
    endForAll: 'إنهاء للجميع',
    endQuestion: 'إنهاء الاجتماع للجميع؟',
    cancel: 'إلغاء',
    participants: 'المشاركون',
    inMeeting: _inMeetingAr,
    waiting: 'في الانتظار',
    admit: 'سماح',
    deny: 'رفض',
    muteParticipant: 'كتم',
    remove: 'إزالة',
    muteAll: 'كتم الجميع',
    mutedByHost: 'كتم المضيف صوتك. اضغط لإلغاء الكتم.',
    gridView: 'عرض الشبكة',
    speakerView: 'عرض المتحدث',
    host: 'المضيف',
    you: 'أنت',
    reconnecting: 'جارٍ إعادة الاتصال…',
    meetingEnded: 'انتهى الاجتماع.',
    left: 'غادرت الاجتماع.',
    removed: 'تمت إزالتك من الاجتماع.',
    denied: 'لم يسمح لك المضيف بالدخول.',
    connectionLost: 'انقطع الاتصال.',
    close: 'إغلاق',
    actionFailed: 'لم ينجح ذلك. حاول مرة أخرى.',
  );

  /// The built-in texts for [locale]: Arabic for `ar`, English otherwise.
  static PiShiftMeetingTexts forLocale(Locale? locale) =>
      locale?.languageCode == 'ar' ? arabic : const PiShiftMeetingTexts();

  static String _isSharing(String name) => '$name is sharing their screen';
  static String _isSharingAr(String name) => '$name يشارك شاشته';
  static String _inMeeting(int n) => 'In the meeting ($n)';
  static String _inMeetingAr(int n) => 'في الاجتماع ($n)';

  final String readyToJoin;
  final String yourName;
  final String join;
  final String joining;
  final String joinFailed;
  final String cameraOffLabel;
  final String mute;
  final String unmute;
  final String cameraOn;
  final String cameraOff;
  final String switchCamera;
  final String shareScreen;
  final String stopSharing;

  /// Over a shared screen, e.g. "Amina is sharing their screen".
  final String Function(String name) isSharing;
  final String lobbyTitle;
  final String lobbyBody;
  final String leave;
  final String endForAll;
  final String endQuestion;
  final String cancel;
  final String participants;

  /// The participants panel's heading, e.g. "In the meeting (4)".
  final String Function(int count) inMeeting;
  final String waiting;
  final String admit;
  final String deny;
  final String muteParticipant;
  final String remove;
  final String muteAll;

  /// Shown when the host (or mute-all) turned your microphone off.
  final String mutedByHost;
  final String gridView;
  final String speakerView;
  final String host;
  final String you;
  final String reconnecting;
  final String meetingEnded;
  final String left;
  final String removed;
  final String denied;
  final String connectionLost;
  final String close;
  final String actionFailed;

  PiShiftMeetingTexts copyWith({
    String? readyToJoin,
    String? yourName,
    String? join,
    String? joining,
    String? joinFailed,
    String? cameraOffLabel,
    String? mute,
    String? unmute,
    String? cameraOn,
    String? cameraOff,
    String? switchCamera,
    String? shareScreen,
    String? stopSharing,
    String Function(String name)? isSharing,
    String? lobbyTitle,
    String? lobbyBody,
    String? leave,
    String? endForAll,
    String? endQuestion,
    String? cancel,
    String? participants,
    String Function(int count)? inMeeting,
    String? waiting,
    String? admit,
    String? deny,
    String? muteParticipant,
    String? remove,
    String? muteAll,
    String? mutedByHost,
    String? gridView,
    String? speakerView,
    String? host,
    String? you,
    String? reconnecting,
    String? meetingEnded,
    String? left,
    String? removed,
    String? denied,
    String? connectionLost,
    String? close,
    String? actionFailed,
  }) => PiShiftMeetingTexts(
    readyToJoin: readyToJoin ?? this.readyToJoin,
    yourName: yourName ?? this.yourName,
    join: join ?? this.join,
    joining: joining ?? this.joining,
    joinFailed: joinFailed ?? this.joinFailed,
    cameraOffLabel: cameraOffLabel ?? this.cameraOffLabel,
    mute: mute ?? this.mute,
    unmute: unmute ?? this.unmute,
    cameraOn: cameraOn ?? this.cameraOn,
    cameraOff: cameraOff ?? this.cameraOff,
    switchCamera: switchCamera ?? this.switchCamera,
    shareScreen: shareScreen ?? this.shareScreen,
    stopSharing: stopSharing ?? this.stopSharing,
    isSharing: isSharing ?? this.isSharing,
    lobbyTitle: lobbyTitle ?? this.lobbyTitle,
    lobbyBody: lobbyBody ?? this.lobbyBody,
    leave: leave ?? this.leave,
    endForAll: endForAll ?? this.endForAll,
    endQuestion: endQuestion ?? this.endQuestion,
    cancel: cancel ?? this.cancel,
    participants: participants ?? this.participants,
    inMeeting: inMeeting ?? this.inMeeting,
    waiting: waiting ?? this.waiting,
    admit: admit ?? this.admit,
    deny: deny ?? this.deny,
    muteParticipant: muteParticipant ?? this.muteParticipant,
    remove: remove ?? this.remove,
    muteAll: muteAll ?? this.muteAll,
    mutedByHost: mutedByHost ?? this.mutedByHost,
    gridView: gridView ?? this.gridView,
    speakerView: speakerView ?? this.speakerView,
    host: host ?? this.host,
    you: you ?? this.you,
    reconnecting: reconnecting ?? this.reconnecting,
    meetingEnded: meetingEnded ?? this.meetingEnded,
    left: left ?? this.left,
    removed: removed ?? this.removed,
    denied: denied ?? this.denied,
    connectionLost: connectionLost ?? this.connectionLost,
    close: close ?? this.close,
    actionFailed: actionFailed ?? this.actionFailed,
  );
}
