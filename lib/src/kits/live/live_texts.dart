import 'package:flutter/widgets.dart';

/// Every word the live streaming kit shows. English and Arabic come built in;
/// pass your own (or `copyWith` one) for other languages or wording.
@immutable
class PiShiftLiveTexts {
  const PiShiftLiveTexts({
    this.live = 'LIVE',
    this.viewers = _viewers,
    this.host = 'Host',
    this.coHost = 'Co-host',
    this.you = 'You',
    this.waitingForHost = 'Waiting for the host to go live…',
    this.cameraOffLabel = 'Camera off',
    this.mute = 'Mute',
    this.unmute = 'Unmute',
    this.cameraOn = 'Turn camera on',
    this.cameraOff = 'Turn camera off',
    this.switchCamera = 'Flip camera',
    this.endLive = 'End live',
    this.endLiveQuestion = 'End the live for everyone?',
    this.cancel = 'Cancel',
    this.leave = 'Leave',
    this.raiseHand = 'Ask to join',
    this.lowerHand = 'Lower hand',
    this.handRaised = 'Your hand is raised. The host can invite you on.',
    this.invited = 'The host invited you to join the live.',
    this.accept = 'Join',
    this.decline = 'Not now',
    this.onStage = 'You are live with the host.',
    this.leaveStage = 'Leave the stage',
    this.raisedHands = 'Requests to join',
    this.noRequests = 'No requests yet.',
    this.invite = 'Invite',
    this.bringUp = 'Bring on',
    this.dismiss = 'Dismiss',
    this.sendBack = 'Remove from live',
    this.cancelInvitation = 'Cancel invitation',
    this.invitedLabel = 'Invited',
    this.chatHint = 'Say something…',
    this.send = 'Send',
    this.chat = 'Chat',
    this.reconnecting = 'Reconnecting…',
    this.liveEnded = 'The live has ended.',
    this.left = 'You left the live.',
    this.removed = 'You were removed from the live.',
    this.connectionLost = 'Connection lost.',
    this.close = 'Close',
    this.actionFailed = 'That did not work. Try again.',
  });

  /// Arabic.
  static const arabic = PiShiftLiveTexts(
    live: 'مباشر',
    viewers: _viewersAr,
    host: 'المضيف',
    coHost: 'ضيف',
    you: 'أنت',
    waitingForHost: 'في انتظار بدء البث…',
    cameraOffLabel: 'الكاميرا متوقفة',
    mute: 'كتم الصوت',
    unmute: 'إلغاء الكتم',
    cameraOn: 'تشغيل الكاميرا',
    cameraOff: 'إيقاف الكاميرا',
    switchCamera: 'تبديل الكاميرا',
    endLive: 'إنهاء البث',
    endLiveQuestion: 'إنهاء البث للجميع؟',
    cancel: 'إلغاء',
    leave: 'مغادرة',
    raiseHand: 'طلب الانضمام',
    lowerHand: 'خفض اليد',
    handRaised: 'يدك مرفوعة. يمكن للمضيف دعوتك.',
    invited: 'دعاك المضيف للانضمام إلى البث.',
    accept: 'انضمام',
    decline: 'ليس الآن',
    onStage: 'أنت في البث مع المضيف.',
    leaveStage: 'مغادرة المنصة',
    raisedHands: 'طلبات الانضمام',
    noRequests: 'لا توجد طلبات بعد.',
    invite: 'دعوة',
    bringUp: 'إضافة إلى البث',
    dismiss: 'تجاهل',
    sendBack: 'إخراج من البث',
    cancelInvitation: 'إلغاء الدعوة',
    invitedLabel: 'مدعو',
    chatHint: 'اكتب تعليقًا…',
    send: 'إرسال',
    chat: 'الدردشة',
    reconnecting: 'جارٍ إعادة الاتصال…',
    liveEnded: 'انتهى البث.',
    left: 'غادرت البث.',
    removed: 'تمت إزالتك من البث.',
    connectionLost: 'انقطع الاتصال.',
    close: 'إغلاق',
    actionFailed: 'لم ينجح ذلك. حاول مرة أخرى.',
  );

  /// The built-in texts for [locale]: Arabic for `ar`, English otherwise.
  static PiShiftLiveTexts forLocale(Locale? locale) => locale?.languageCode == 'ar' ? arabic : const PiShiftLiveTexts();

  static String _viewers(int n) => n == 1 ? '1 watching' : '$n watching';
  static String _viewersAr(int n) => '$n يشاهدون';

  final String live;

  /// The viewer count, e.g. "12 watching".
  final String Function(int count) viewers;
  final String host;
  final String coHost;
  final String you;
  final String waitingForHost;
  final String cameraOffLabel;
  final String mute;
  final String unmute;
  final String cameraOn;
  final String cameraOff;
  final String switchCamera;
  final String endLive;
  final String endLiveQuestion;
  final String cancel;
  final String leave;
  final String raiseHand;
  final String lowerHand;
  final String handRaised;
  final String invited;
  final String accept;
  final String decline;
  final String onStage;
  final String leaveStage;
  final String raisedHands;
  final String noRequests;
  final String invite;
  final String bringUp;
  final String dismiss;
  final String sendBack;
  final String cancelInvitation;
  final String invitedLabel;
  final String chatHint;
  final String send;
  final String chat;
  final String reconnecting;
  final String liveEnded;
  final String left;
  final String removed;
  final String connectionLost;
  final String close;
  final String actionFailed;

  PiShiftLiveTexts copyWith({
    String? live,
    String Function(int count)? viewers,
    String? host,
    String? coHost,
    String? you,
    String? waitingForHost,
    String? cameraOffLabel,
    String? mute,
    String? unmute,
    String? cameraOn,
    String? cameraOff,
    String? switchCamera,
    String? endLive,
    String? endLiveQuestion,
    String? cancel,
    String? leave,
    String? raiseHand,
    String? lowerHand,
    String? handRaised,
    String? invited,
    String? accept,
    String? decline,
    String? onStage,
    String? leaveStage,
    String? raisedHands,
    String? noRequests,
    String? invite,
    String? bringUp,
    String? dismiss,
    String? sendBack,
    String? cancelInvitation,
    String? invitedLabel,
    String? chatHint,
    String? send,
    String? chat,
    String? reconnecting,
    String? liveEnded,
    String? left,
    String? removed,
    String? connectionLost,
    String? close,
    String? actionFailed,
  }) => PiShiftLiveTexts(
    live: live ?? this.live,
    viewers: viewers ?? this.viewers,
    host: host ?? this.host,
    coHost: coHost ?? this.coHost,
    you: you ?? this.you,
    waitingForHost: waitingForHost ?? this.waitingForHost,
    cameraOffLabel: cameraOffLabel ?? this.cameraOffLabel,
    mute: mute ?? this.mute,
    unmute: unmute ?? this.unmute,
    cameraOn: cameraOn ?? this.cameraOn,
    cameraOff: cameraOff ?? this.cameraOff,
    switchCamera: switchCamera ?? this.switchCamera,
    endLive: endLive ?? this.endLive,
    endLiveQuestion: endLiveQuestion ?? this.endLiveQuestion,
    cancel: cancel ?? this.cancel,
    leave: leave ?? this.leave,
    raiseHand: raiseHand ?? this.raiseHand,
    lowerHand: lowerHand ?? this.lowerHand,
    handRaised: handRaised ?? this.handRaised,
    invited: invited ?? this.invited,
    accept: accept ?? this.accept,
    decline: decline ?? this.decline,
    onStage: onStage ?? this.onStage,
    leaveStage: leaveStage ?? this.leaveStage,
    raisedHands: raisedHands ?? this.raisedHands,
    noRequests: noRequests ?? this.noRequests,
    invite: invite ?? this.invite,
    bringUp: bringUp ?? this.bringUp,
    dismiss: dismiss ?? this.dismiss,
    sendBack: sendBack ?? this.sendBack,
    cancelInvitation: cancelInvitation ?? this.cancelInvitation,
    invitedLabel: invitedLabel ?? this.invitedLabel,
    chatHint: chatHint ?? this.chatHint,
    send: send ?? this.send,
    chat: chat ?? this.chat,
    reconnecting: reconnecting ?? this.reconnecting,
    liveEnded: liveEnded ?? this.liveEnded,
    left: left ?? this.left,
    removed: removed ?? this.removed,
    connectionLost: connectionLost ?? this.connectionLost,
    close: close ?? this.close,
    actionFailed: actionFailed ?? this.actionFailed,
  );
}
