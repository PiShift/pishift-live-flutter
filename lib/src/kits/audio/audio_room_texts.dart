import 'package:flutter/widgets.dart';

/// Every word the audio room kit shows. English and Arabic come built in;
/// pass your own (or `copyWith` one) for other languages or wording.
@immutable
class PiShiftAudioRoomTexts {
  const PiShiftAudioRoomTexts({
    this.host = 'Host',
    this.you = 'You',
    this.seat = _seat,
    this.emptySeat = 'Empty',
    this.lockedSeat = 'Locked',
    this.invitedSeat = 'Invited',
    this.listeners = 'Listeners',
    this.noListeners = 'No one is listening yet.',
    this.speaking = 'speaking',
    this.muted = 'muted',
    this.handUp = 'hand raised',
    this.mute = 'Mute',
    this.unmute = 'Unmute',
    this.raiseHand = 'Raise hand',
    this.lowerHand = 'Lower hand',
    this.handRaised = 'Your hand is raised. The host can invite you to speak.',
    this.invited = 'The host invited you to speak.',
    this.accept = 'Speak',
    this.decline = 'Not now',
    this.leaveStage = 'Back to listening',
    this.leaveQuietly = 'Leave quietly',
    this.raisedHands = 'Raised hands',
    this.noHands = 'No hands raised.',
    this.bringUp = 'Bring up',
    this.invite = 'Invite to speak',
    this.dismiss = 'Dismiss',
    this.sendBack = 'Move to listeners',
    this.muteSpeaker = 'Mute',
    this.lockSeat = 'Lock seat',
    this.unlockSeat = 'Unlock seat',
    this.cancelInvitation = 'Cancel invitation',
    this.bringSomeoneUp = 'Bring someone up',
    this.reconnecting = 'Reconnecting…',
    this.roomClosed = 'The room has closed.',
    this.left = 'You left the room.',
    this.removed = 'You were removed from the room.',
    this.connectionLost = 'Connection lost.',
    this.close = 'Close',
    this.actionFailed = 'That did not work. Try again.',
  });

  /// Arabic.
  static const arabic = PiShiftAudioRoomTexts(
    host: 'المضيف',
    you: 'أنت',
    seat: _seatAr,
    emptySeat: 'فارغ',
    lockedSeat: 'مقفل',
    invitedSeat: 'مدعو',
    listeners: 'المستمعون',
    noListeners: 'لا يوجد مستمعون بعد.',
    speaking: 'يتحدث',
    muted: 'مكتوم',
    handUp: 'رفع يده',
    mute: 'كتم الصوت',
    unmute: 'إلغاء الكتم',
    raiseHand: 'رفع اليد',
    lowerHand: 'خفض اليد',
    handRaised: 'يدك مرفوعة. يمكن للمضيف دعوتك للتحدث.',
    invited: 'دعاك المضيف للتحدث.',
    accept: 'تحدّث',
    decline: 'ليس الآن',
    leaveStage: 'العودة إلى الاستماع',
    leaveQuietly: 'مغادرة بهدوء',
    raisedHands: 'الأيادي المرفوعة',
    noHands: 'لا توجد أيادٍ مرفوعة.',
    bringUp: 'إصعاد',
    invite: 'دعوة للتحدث',
    dismiss: 'تجاهل',
    sendBack: 'نقل إلى المستمعين',
    muteSpeaker: 'كتم',
    lockSeat: 'قفل المقعد',
    unlockSeat: 'فتح المقعد',
    cancelInvitation: 'إلغاء الدعوة',
    bringSomeoneUp: 'إصعاد شخص',
    reconnecting: 'جارٍ إعادة الاتصال…',
    roomClosed: 'أُغلقت الغرفة.',
    left: 'غادرت الغرفة.',
    removed: 'تمت إزالتك من الغرفة.',
    connectionLost: 'انقطع الاتصال.',
    close: 'إغلاق',
    actionFailed: 'لم ينجح ذلك. حاول مرة أخرى.',
  );

  /// The built-in texts for [locale]: Arabic for `ar`, English otherwise.
  static PiShiftAudioRoomTexts forLocale(Locale? locale) =>
      locale?.languageCode == 'ar' ? arabic : const PiShiftAudioRoomTexts();

  static String _seat(int n) => 'Seat $n';
  static String _seatAr(int n) => 'المقعد $n';

  final String host;
  final String you;

  /// A seat's name, e.g. "Seat 3".
  final String Function(int number) seat;
  final String emptySeat;
  final String lockedSeat;
  final String invitedSeat;
  final String listeners;
  final String noListeners;

  /// Read out after a speaker's name.
  final String speaking;
  final String muted;
  final String handUp;
  final String mute;
  final String unmute;
  final String raiseHand;
  final String lowerHand;
  final String handRaised;
  final String invited;
  final String accept;
  final String decline;
  final String leaveStage;
  final String leaveQuietly;
  final String raisedHands;
  final String noHands;
  final String bringUp;
  final String invite;
  final String dismiss;
  final String sendBack;
  final String muteSpeaker;
  final String lockSeat;
  final String unlockSeat;
  final String cancelInvitation;
  final String bringSomeoneUp;
  final String reconnecting;
  final String roomClosed;
  final String left;
  final String removed;
  final String connectionLost;
  final String close;
  final String actionFailed;

  PiShiftAudioRoomTexts copyWith({
    String? host,
    String? you,
    String Function(int number)? seat,
    String? emptySeat,
    String? lockedSeat,
    String? invitedSeat,
    String? listeners,
    String? noListeners,
    String? speaking,
    String? muted,
    String? handUp,
    String? mute,
    String? unmute,
    String? raiseHand,
    String? lowerHand,
    String? handRaised,
    String? invited,
    String? accept,
    String? decline,
    String? leaveStage,
    String? leaveQuietly,
    String? raisedHands,
    String? noHands,
    String? bringUp,
    String? invite,
    String? dismiss,
    String? sendBack,
    String? muteSpeaker,
    String? lockSeat,
    String? unlockSeat,
    String? cancelInvitation,
    String? bringSomeoneUp,
    String? reconnecting,
    String? roomClosed,
    String? left,
    String? removed,
    String? connectionLost,
    String? close,
    String? actionFailed,
  }) => PiShiftAudioRoomTexts(
    host: host ?? this.host,
    you: you ?? this.you,
    seat: seat ?? this.seat,
    emptySeat: emptySeat ?? this.emptySeat,
    lockedSeat: lockedSeat ?? this.lockedSeat,
    invitedSeat: invitedSeat ?? this.invitedSeat,
    listeners: listeners ?? this.listeners,
    noListeners: noListeners ?? this.noListeners,
    speaking: speaking ?? this.speaking,
    muted: muted ?? this.muted,
    handUp: handUp ?? this.handUp,
    mute: mute ?? this.mute,
    unmute: unmute ?? this.unmute,
    raiseHand: raiseHand ?? this.raiseHand,
    lowerHand: lowerHand ?? this.lowerHand,
    handRaised: handRaised ?? this.handRaised,
    invited: invited ?? this.invited,
    accept: accept ?? this.accept,
    decline: decline ?? this.decline,
    leaveStage: leaveStage ?? this.leaveStage,
    leaveQuietly: leaveQuietly ?? this.leaveQuietly,
    raisedHands: raisedHands ?? this.raisedHands,
    noHands: noHands ?? this.noHands,
    bringUp: bringUp ?? this.bringUp,
    invite: invite ?? this.invite,
    dismiss: dismiss ?? this.dismiss,
    sendBack: sendBack ?? this.sendBack,
    muteSpeaker: muteSpeaker ?? this.muteSpeaker,
    lockSeat: lockSeat ?? this.lockSeat,
    unlockSeat: unlockSeat ?? this.unlockSeat,
    cancelInvitation: cancelInvitation ?? this.cancelInvitation,
    bringSomeoneUp: bringSomeoneUp ?? this.bringSomeoneUp,
    reconnecting: reconnecting ?? this.reconnecting,
    roomClosed: roomClosed ?? this.roomClosed,
    left: left ?? this.left,
    removed: removed ?? this.removed,
    connectionLost: connectionLost ?? this.connectionLost,
    close: close ?? this.close,
    actionFailed: actionFailed ?? this.actionFailed,
  );
}
