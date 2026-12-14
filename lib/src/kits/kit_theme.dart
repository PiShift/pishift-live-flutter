import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Colours, fonts and shapes of the live, audio room and meeting kits.
///
/// Set it once in your app's theme, `ThemeData(extensions: [PiShiftKitTheme(...)])`,
/// or pass it to a kit's screen. Anything left null follows your app's
/// [ThemeData] (its colour scheme and text theme), on a dark background.
@immutable
class PiShiftKitTheme extends ThemeExtension<PiShiftKitTheme> {
  const PiShiftKitTheme({
    this.backgroundColor,
    this.surfaceColor,
    this.foregroundColor,
    this.mutedForegroundColor,
    this.accentColor,
    this.accentForegroundColor,
    this.speakingColor,
    this.dangerColor,
    this.controlColor,
    this.controlActiveColor,
    this.controlActiveForegroundColor,
    this.avatarColor,
    this.titleStyle,
    this.bodyStyle,
    this.labelStyle,
    this.controlSize,
    this.tileRadius,
  });

  final Color? backgroundColor;

  /// Tiles, panels, sheets and the chat field.
  final Color? surfaceColor;
  final Color? foregroundColor;

  /// Secondary text: counts, labels, hints.
  final Color? mutedForegroundColor;

  /// Main buttons (accept, raise hand, join) and badges.
  final Color? accentColor;
  final Color? accentForegroundColor;

  /// The ring around someone who is talking.
  final Color? speakingColor;

  /// End, leave, remove; the "live" badge.
  final Color? dangerColor;

  /// Round control buttons.
  final Color? controlColor;

  /// A control that is on (muted, hand raised).
  final Color? controlActiveColor;
  final Color? controlActiveForegroundColor;
  final Color? avatarColor;
  final TextStyle? titleStyle;
  final TextStyle? bodyStyle;

  /// Small text: names on tiles, badges.
  final TextStyle? labelStyle;

  /// Diameter of the control buttons (at least 48 for touch).
  final double? controlSize;

  /// Corner radius of video tiles and panels.
  final double? tileRadius;

  /// The theme in effect: [override], then the app theme's extension, then defaults.
  static ResolvedKitTheme of(BuildContext context, [PiShiftKitTheme? override]) {
    final theme = Theme.of(context);
    final ext = theme.extension<PiShiftKitTheme>();
    T? pick<T>(T? Function(PiShiftKitTheme t) f) =>
        (override == null ? null : f(override)) ?? (ext == null ? null : f(ext));

    final scheme = theme.colorScheme;
    final background = pick((t) => t.backgroundColor) ?? const Color(0xFF0F172A);
    final foreground = pick((t) => t.foregroundColor) ?? Colors.white;
    final muted = pick((t) => t.mutedForegroundColor) ?? foreground.withValues(alpha: 0.72);
    final text = theme.textTheme;

    return ResolvedKitTheme(
      backgroundColor: background,
      surfaceColor: pick((t) => t.surfaceColor) ?? const Color(0xFF1E293B),
      foregroundColor: foreground,
      mutedForegroundColor: muted,
      accentColor: pick((t) => t.accentColor) ?? scheme.primary,
      accentForegroundColor: pick((t) => t.accentForegroundColor) ?? scheme.onPrimary,
      speakingColor: pick((t) => t.speakingColor) ?? const Color(0xFF22C55E),
      dangerColor: pick((t) => t.dangerColor) ?? const Color(0xFFDC2626),
      controlColor: pick((t) => t.controlColor) ?? foreground.withValues(alpha: 0.16),
      controlActiveColor: pick((t) => t.controlActiveColor) ?? foreground,
      controlActiveForegroundColor: pick((t) => t.controlActiveForegroundColor) ?? background,
      avatarColor: pick((t) => t.avatarColor) ?? scheme.primary,
      titleStyle: (text.titleLarge ?? const TextStyle(fontSize: 22))
          .copyWith(color: foreground, fontWeight: FontWeight.w600)
          .merge(pick((t) => t.titleStyle)),
      bodyStyle: (text.bodyLarge ?? const TextStyle(fontSize: 16))
          .copyWith(color: foreground)
          .merge(pick((t) => t.bodyStyle)),
      labelStyle: (text.labelLarge ?? const TextStyle(fontSize: 14))
          .copyWith(color: foreground, fontWeight: FontWeight.w500)
          .merge(pick((t) => t.labelStyle)),
      controlSize: (pick((t) => t.controlSize) ?? 52).clamp(48, 96).toDouble(),
      tileRadius: pick((t) => t.tileRadius) ?? 16,
    );
  }

  @override
  PiShiftKitTheme copyWith({
    Color? backgroundColor,
    Color? surfaceColor,
    Color? foregroundColor,
    Color? mutedForegroundColor,
    Color? accentColor,
    Color? accentForegroundColor,
    Color? speakingColor,
    Color? dangerColor,
    Color? controlColor,
    Color? controlActiveColor,
    Color? controlActiveForegroundColor,
    Color? avatarColor,
    TextStyle? titleStyle,
    TextStyle? bodyStyle,
    TextStyle? labelStyle,
    double? controlSize,
    double? tileRadius,
  }) => PiShiftKitTheme(
    backgroundColor: backgroundColor ?? this.backgroundColor,
    surfaceColor: surfaceColor ?? this.surfaceColor,
    foregroundColor: foregroundColor ?? this.foregroundColor,
    mutedForegroundColor: mutedForegroundColor ?? this.mutedForegroundColor,
    accentColor: accentColor ?? this.accentColor,
    accentForegroundColor: accentForegroundColor ?? this.accentForegroundColor,
    speakingColor: speakingColor ?? this.speakingColor,
    dangerColor: dangerColor ?? this.dangerColor,
    controlColor: controlColor ?? this.controlColor,
    controlActiveColor: controlActiveColor ?? this.controlActiveColor,
    controlActiveForegroundColor: controlActiveForegroundColor ?? this.controlActiveForegroundColor,
    avatarColor: avatarColor ?? this.avatarColor,
    titleStyle: titleStyle ?? this.titleStyle,
    bodyStyle: bodyStyle ?? this.bodyStyle,
    labelStyle: labelStyle ?? this.labelStyle,
    controlSize: controlSize ?? this.controlSize,
    tileRadius: tileRadius ?? this.tileRadius,
  );

  @override
  PiShiftKitTheme lerp(PiShiftKitTheme? other, double t) {
    if (other == null) return this;
    return PiShiftKitTheme(
      backgroundColor: Color.lerp(backgroundColor, other.backgroundColor, t),
      surfaceColor: Color.lerp(surfaceColor, other.surfaceColor, t),
      foregroundColor: Color.lerp(foregroundColor, other.foregroundColor, t),
      mutedForegroundColor: Color.lerp(mutedForegroundColor, other.mutedForegroundColor, t),
      accentColor: Color.lerp(accentColor, other.accentColor, t),
      accentForegroundColor: Color.lerp(accentForegroundColor, other.accentForegroundColor, t),
      speakingColor: Color.lerp(speakingColor, other.speakingColor, t),
      dangerColor: Color.lerp(dangerColor, other.dangerColor, t),
      controlColor: Color.lerp(controlColor, other.controlColor, t),
      controlActiveColor: Color.lerp(controlActiveColor, other.controlActiveColor, t),
      controlActiveForegroundColor: Color.lerp(controlActiveForegroundColor, other.controlActiveForegroundColor, t),
      avatarColor: Color.lerp(avatarColor, other.avatarColor, t),
      titleStyle: TextStyle.lerp(titleStyle, other.titleStyle, t),
      bodyStyle: TextStyle.lerp(bodyStyle, other.bodyStyle, t),
      labelStyle: TextStyle.lerp(labelStyle, other.labelStyle, t),
      controlSize: lerpDouble(controlSize, other.controlSize, t),
      tileRadius: lerpDouble(tileRadius, other.tileRadius, t),
    );
  }
}

/// [PiShiftKitTheme] with every value filled in.
@immutable
class ResolvedKitTheme {
  const ResolvedKitTheme({
    required this.backgroundColor,
    required this.surfaceColor,
    required this.foregroundColor,
    required this.mutedForegroundColor,
    required this.accentColor,
    required this.accentForegroundColor,
    required this.speakingColor,
    required this.dangerColor,
    required this.controlColor,
    required this.controlActiveColor,
    required this.controlActiveForegroundColor,
    required this.avatarColor,
    required this.titleStyle,
    required this.bodyStyle,
    required this.labelStyle,
    required this.controlSize,
    required this.tileRadius,
  });

  final Color backgroundColor;
  final Color surfaceColor;
  final Color foregroundColor;
  final Color mutedForegroundColor;
  final Color accentColor;
  final Color accentForegroundColor;
  final Color speakingColor;
  final Color dangerColor;
  final Color controlColor;
  final Color controlActiveColor;
  final Color controlActiveForegroundColor;
  final Color avatarColor;
  final TextStyle titleStyle;
  final TextStyle bodyStyle;
  final TextStyle labelStyle;
  final double controlSize;
  final double tileRadius;

  TextStyle get mutedStyle => bodyStyle.copyWith(color: mutedForegroundColor, fontSize: 14);
}
