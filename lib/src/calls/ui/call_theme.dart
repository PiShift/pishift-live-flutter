import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Colours, fonts and shapes of the call screens.
///
/// Set it once in your app's theme, `ThemeData(extensions: [PiShiftCallTheme(...)])`,
/// or pass it to [PiShiftCallScreen]. Anything left null follows your app's
/// [ThemeData] (its colour scheme and text theme), on a dark call background.
@immutable
class PiShiftCallTheme extends ThemeExtension<PiShiftCallTheme> {
  const PiShiftCallTheme({
    this.backgroundColor,
    this.foregroundColor,
    this.mutedForegroundColor,
    this.controlColor,
    this.controlActiveColor,
    this.controlActiveForegroundColor,
    this.endColor,
    this.avatarColor,
    this.nameStyle,
    this.statusStyle,
    this.controlSize,
    this.previewRadius,
  });

  final Color? backgroundColor;
  final Color? foregroundColor;

  /// Secondary text: status, timer, labels.
  final Color? mutedForegroundColor;

  /// Round control buttons.
  final Color? controlColor;

  /// A control that is on (muted, speaker on).
  final Color? controlActiveColor;
  final Color? controlActiveForegroundColor;

  /// The end-call button.
  final Color? endColor;
  final Color? avatarColor;
  final TextStyle? nameStyle;
  final TextStyle? statusStyle;

  /// Diameter of the control buttons (at least 48 for touch).
  final double? controlSize;

  /// Corner radius of your own camera preview.
  final double? previewRadius;

  /// The theme in effect: [override], then the app theme's extension, then defaults.
  static ResolvedCallTheme of(BuildContext context, [PiShiftCallTheme? override]) {
    final theme = Theme.of(context);
    final ext = theme.extension<PiShiftCallTheme>();
    T? pick<T>(T? Function(PiShiftCallTheme t) f) =>
        (override == null ? null : f(override)) ?? (ext == null ? null : f(ext));

    final scheme = theme.colorScheme;
    final foreground = pick((t) => t.foregroundColor) ?? Colors.white;
    final muted = pick((t) => t.mutedForegroundColor) ?? foreground.withValues(alpha: 0.72);
    final text = theme.textTheme;

    return ResolvedCallTheme(
      backgroundColor: pick((t) => t.backgroundColor) ?? const Color(0xFF0F172A),
      foregroundColor: foreground,
      mutedForegroundColor: muted,
      controlColor: pick((t) => t.controlColor) ?? foreground.withValues(alpha: 0.16),
      controlActiveColor: pick((t) => t.controlActiveColor) ?? foreground,
      controlActiveForegroundColor: pick((t) => t.controlActiveForegroundColor) ?? const Color(0xFF0F172A),
      endColor: pick((t) => t.endColor) ?? const Color(0xFFDC2626),
      avatarColor: pick((t) => t.avatarColor) ?? scheme.primary,
      nameStyle: (text.headlineSmall ?? const TextStyle(fontSize: 24))
          .copyWith(color: foreground, fontWeight: FontWeight.w600)
          .merge(pick((t) => t.nameStyle)),
      statusStyle: (text.bodyLarge ?? const TextStyle(fontSize: 16))
          .copyWith(color: muted, fontFeatures: const [FontFeature.tabularFigures()])
          .merge(pick((t) => t.statusStyle)),
      controlSize: (pick((t) => t.controlSize) ?? 64).clamp(48, 120).toDouble(),
      previewRadius: pick((t) => t.previewRadius) ?? 16,
    );
  }

  @override
  PiShiftCallTheme copyWith({
    Color? backgroundColor,
    Color? foregroundColor,
    Color? mutedForegroundColor,
    Color? controlColor,
    Color? controlActiveColor,
    Color? controlActiveForegroundColor,
    Color? endColor,
    Color? avatarColor,
    TextStyle? nameStyle,
    TextStyle? statusStyle,
    double? controlSize,
    double? previewRadius,
  }) => PiShiftCallTheme(
    backgroundColor: backgroundColor ?? this.backgroundColor,
    foregroundColor: foregroundColor ?? this.foregroundColor,
    mutedForegroundColor: mutedForegroundColor ?? this.mutedForegroundColor,
    controlColor: controlColor ?? this.controlColor,
    controlActiveColor: controlActiveColor ?? this.controlActiveColor,
    controlActiveForegroundColor: controlActiveForegroundColor ?? this.controlActiveForegroundColor,
    endColor: endColor ?? this.endColor,
    avatarColor: avatarColor ?? this.avatarColor,
    nameStyle: nameStyle ?? this.nameStyle,
    statusStyle: statusStyle ?? this.statusStyle,
    controlSize: controlSize ?? this.controlSize,
    previewRadius: previewRadius ?? this.previewRadius,
  );

  @override
  PiShiftCallTheme lerp(PiShiftCallTheme? other, double t) {
    if (other == null) return this;
    return PiShiftCallTheme(
      backgroundColor: Color.lerp(backgroundColor, other.backgroundColor, t),
      foregroundColor: Color.lerp(foregroundColor, other.foregroundColor, t),
      mutedForegroundColor: Color.lerp(mutedForegroundColor, other.mutedForegroundColor, t),
      controlColor: Color.lerp(controlColor, other.controlColor, t),
      controlActiveColor: Color.lerp(controlActiveColor, other.controlActiveColor, t),
      controlActiveForegroundColor: Color.lerp(controlActiveForegroundColor, other.controlActiveForegroundColor, t),
      endColor: Color.lerp(endColor, other.endColor, t),
      avatarColor: Color.lerp(avatarColor, other.avatarColor, t),
      nameStyle: TextStyle.lerp(nameStyle, other.nameStyle, t),
      statusStyle: TextStyle.lerp(statusStyle, other.statusStyle, t),
      controlSize: lerpDouble(controlSize, other.controlSize, t),
      previewRadius: lerpDouble(previewRadius, other.previewRadius, t),
    );
  }
}

/// [PiShiftCallTheme] with every value filled in.
@immutable
class ResolvedCallTheme {
  const ResolvedCallTheme({
    required this.backgroundColor,
    required this.foregroundColor,
    required this.mutedForegroundColor,
    required this.controlColor,
    required this.controlActiveColor,
    required this.controlActiveForegroundColor,
    required this.endColor,
    required this.avatarColor,
    required this.nameStyle,
    required this.statusStyle,
    required this.controlSize,
    required this.previewRadius,
  });

  final Color backgroundColor;
  final Color foregroundColor;
  final Color mutedForegroundColor;
  final Color controlColor;
  final Color controlActiveColor;
  final Color controlActiveForegroundColor;
  final Color endColor;
  final Color avatarColor;
  final TextStyle nameStyle;
  final TextStyle statusStyle;
  final double controlSize;
  final double previewRadius;
}
