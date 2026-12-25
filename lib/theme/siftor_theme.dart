import 'package:material_ui/material_ui.dart';

/// Exact editorial color tokens ported 1:1 from Siftor web reference:
/// Warm Paper Light (#F3F0E8) and Espresso Dark (#1C1A17) with #E05A2B accent.
@immutable
class SiftorColors extends ThemeExtension<SiftorColors> {
  const SiftorColors({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceDeep,
    required this.border,
    required this.textPrimary,
    required this.textBody,
    required this.textMuted,
    required this.accent,
    required this.accentHover,
    required this.accentText,
    required this.done,
    required this.doneText,
    required this.later,
    required this.laterText,
    required this.unsub,
    required this.unsubText,
    required this.replied,
    required this.repliedText,
    required this.star,
    required this.starText,
    required this.urgent,
    required this.urgentText,
    required this.generalText,
    required this.toastBg,
    required this.toastBorder,
    required this.toastText,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceDeep;
  final Color border;
  final Color textPrimary;
  final Color textBody;
  final Color textMuted;
  final Color accent;
  final Color accentHover;
  final Color accentText;
  final Color done;
  final Color doneText;
  final Color later;
  final Color laterText;
  final Color unsub;
  final Color unsubText;
  final Color replied;
  final Color repliedText;
  final Color star;
  final Color starText;
  final Color urgent;
  final Color urgentText;
  final Color generalText;
  final Color toastBg;
  final Color toastBorder;
  final Color toastText;

  static const Color paperOffWhite = Color(0xFFFAF8F3);

  static const SiftorColors light = SiftorColors(
    isDark: false,
    background: Color(0xFFF3F0E8),
    surface: Color(0xFFFAF8F3),
    surfaceAlt: Color(0xFFF3F0E8),
    surfaceDeep: Color(0xFFEAE5DA),
    border: Color(0xFFDCD7CB),
    textPrimary: Color(0xFF181715),
    textBody: Color(0xFF35322C),
    textMuted: Color(0xFF6B6860),
    accent: Color(0xFFE05A2B),
    accentHover: Color(0xFFC84C21),
    accentText: Color(0xFFC84C21),
    done: Color(0xFF2E6F4E),
    doneText: Color(0xFF245A3F),
    later: Color(0xFFA46D1B),
    laterText: Color(0xFF865812),
    unsub: Color(0xFF9E3424),
    unsubText: Color(0xFF9E3424),
    replied: Color(0xFF3F5E7A),
    repliedText: Color(0xFF2F4A63),
    star: Color(0xFF2B6CB0),
    starText: Color(0xFF1F548C),
    urgent: Color(0xFFB63E26),
    urgentText: Color(0xFF962F1B),
    generalText: Color(0xFF524F48),
    toastBg: Color(0xFF181715),
    toastBorder: Color(0xFF38332D),
    toastText: Color(0xFFF3F0E8),
  );

  static const SiftorColors dark = SiftorColors(
    isDark: true,
    background: Color(0xFF1C1A17),
    surface: Color(0xFF25221E),
    surfaceAlt: Color(0xFF211E1A),
    surfaceDeep: Color(0xFF1C1A17),
    border: Color(0xFF38332D),
    textPrimary: Color(0xFFF3F0E8),
    textBody: Color(0xFFD9D4C9),
    textMuted: Color(0xFF9C968B),
    accent: Color(0xFFE05A2B),
    accentHover: Color(0xFFC84C21),
    accentText: Color(0xFFF28C65),
    done: Color(0xFF78C097),
    doneText: Color(0xFF8FD1AA),
    later: Color(0xFFDCA852),
    laterText: Color(0xFFDCA852),
    unsub: Color(0xFFE07868),
    unsubText: Color(0xFFE99082),
    replied: Color(0xFF8AB0D0),
    repliedText: Color(0xFF9FC0DC),
    star: Color(0xFF6BA6E8),
    starText: Color(0xFF82B8F2),
    urgent: Color(0xFFE07868),
    urgentText: Color(0xFFE99082),
    generalText: Color(0xFFB5AFA4),
    toastBg: Color(0xFF181715),
    toastBorder: Color(0xFF38332D),
    toastText: Color(0xFFF3F0E8),
  );

  static SiftorColors of(BuildContext context) {
    return Theme.of(context).extension<SiftorColors>() ?? dark;
  }

  @override
  SiftorColors copyWith({
    bool? isDark,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? surfaceDeep,
    Color? border,
    Color? textPrimary,
    Color? textBody,
    Color? textMuted,
    Color? accent,
    Color? accentHover,
    Color? accentText,
    Color? done,
    Color? doneText,
    Color? later,
    Color? laterText,
    Color? unsub,
    Color? unsubText,
    Color? replied,
    Color? repliedText,
    Color? star,
    Color? starText,
    Color? urgent,
    Color? urgentText,
    Color? generalText,
    Color? toastBg,
    Color? toastBorder,
    Color? toastText,
  }) {
    return SiftorColors(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      surfaceDeep: surfaceDeep ?? this.surfaceDeep,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textBody: textBody ?? this.textBody,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      accentText: accentText ?? this.accentText,
      done: done ?? this.done,
      doneText: doneText ?? this.doneText,
      later: later ?? this.later,
      laterText: laterText ?? this.laterText,
      unsub: unsub ?? this.unsub,
      unsubText: unsubText ?? this.unsubText,
      replied: replied ?? this.replied,
      repliedText: repliedText ?? this.repliedText,
      star: star ?? this.star,
      starText: starText ?? this.starText,
      urgent: urgent ?? this.urgent,
      urgentText: urgentText ?? this.urgentText,
      generalText: generalText ?? this.generalText,
      toastBg: toastBg ?? this.toastBg,
      toastBorder: toastBorder ?? this.toastBorder,
      toastText: toastText ?? this.toastText,
    );
  }

  @override
  SiftorColors lerp(ThemeExtension<SiftorColors>? other, double t) {
    if (other is! SiftorColors) return this;
    return SiftorColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      surfaceDeep: Color.lerp(surfaceDeep, other.surfaceDeep, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textBody: Color.lerp(textBody, other.textBody, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      done: Color.lerp(done, other.done, t)!,
      doneText: Color.lerp(doneText, other.doneText, t)!,
      later: Color.lerp(later, other.later, t)!,
      laterText: Color.lerp(laterText, other.laterText, t)!,
      unsub: Color.lerp(unsub, other.unsub, t)!,
      unsubText: Color.lerp(unsubText, other.unsubText, t)!,
      replied: Color.lerp(replied, other.replied, t)!,
      repliedText: Color.lerp(repliedText, other.repliedText, t)!,
      star: Color.lerp(star, other.star, t)!,
      starText: Color.lerp(starText, other.starText, t)!,
      urgent: Color.lerp(urgent, other.urgent, t)!,
      urgentText: Color.lerp(urgentText, other.urgentText, t)!,
      generalText: Color.lerp(generalText, other.generalText, t)!,
      toastBg: Color.lerp(toastBg, other.toastBg, t)!,
      toastBorder: Color.lerp(toastBorder, other.toastBorder, t)!,
      toastText: Color.lerp(toastText, other.toastText, t)!,
    );
  }
}

/// The font families are in pubspec.yaml.
class SiftorTypography {
  static const String _serifFamily = 'Instrument Serif';
  static const String _sansFamily = 'Inter';
  static const String _monoFamily = 'IBM Plex Mono';

  static TextStyle serif({
    double size = 25,
    FontWeight weight = FontWeight.w400,
    FontStyle style = FontStyle.normal,
    double height = 1.15,
    double letterSpacing = -0.25,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: _serifFamily,
      fontSize: size,
      fontWeight: weight,
      fontStyle: style,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextStyle sans({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    double height = 1.5,
    double letterSpacing = 0,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: _sansFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextStyle mono({
    double size = 11,
    FontWeight weight = FontWeight.w500,
    double height = 1.2,
    double letterSpacing = 0.9,
    Color? color,
    bool tabular = false,
  }) {
    return TextStyle(
      fontFamily: _monoFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }
}

ThemeData buildSiftorTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final colors = isDark ? SiftorColors.dark : SiftorColors.light;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: colors.background,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: SiftorColors.paperOffWhite,
      secondary: colors.done,
      onSecondary: SiftorColors.paperOffWhite,
      error: colors.unsub,
      onError: SiftorColors.paperOffWhite,
      surface: colors.surface,
      onSurface: colors.textPrimary,
      outline: colors.border,
    ),
    textTheme: (isDark ? ThemeData.dark() : ThemeData.light()).textTheme.apply(
          fontFamily: SiftorTypography._sansFamily,
          bodyColor: colors.textBody,
          displayColor: colors.textPrimary,
        ),
    dividerColor: colors.border,
    extensions: [colors],
  );
}
