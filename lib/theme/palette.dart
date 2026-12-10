import 'package:material_ui/material_ui.dart';

/// Chashaku's colors. The room (生成り・墨・抹茶) follows Temae and Sumidemae;
/// the 棗 adds lacquer, and the charts add three colors for the models.
class ChaPalette {
  const ChaPalette({
    required this.brightness,
    required this.paper,
    required this.fiber,
    required this.ink,
    required this.seat,
    required this.surface,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentText,
    required this.failure,
    required this.warning,
    required this.selection,
    required this.matcha,
    required this.hollow,
    required this.lacquer,
    required this.vermilion,
    required this.seriesA,
    required this.seriesB,
    required this.seriesC,
  });

  final Brightness brightness;

  /// 和紙: the window behind everything.
  final Color paper;
  final Color fiber;

  /// 墨: the brand and the selected tab's rule.
  final Color ink;

  /// The row under the pointer.
  final Color seat;
  final Color surface;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentText;

  /// 弁柄 and 柿: states only.
  final Color failure;
  final Color warning;
  final Color selection;

  /// 抹茶 inside the 棗, and the empty part above it.
  final Color matcha;
  final Color hollow;

  /// 黒棗 and 朱棗.
  final Color lacquer;
  final Color vermilion;

  /// Chart colors: Opus, Sonnet and Haiku, in that order.
  final Color seriesA;
  final Color seriesB;
  final Color seriesC;

  static ChaPalette of(BuildContext context) =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark ? night : day;

  bool get isDark => brightness == Brightness.dark;

  static const ChaPalette day = ChaPalette(
    brightness: Brightness.light,
    paper: Color(0xFFEBE5D8),
    fiber: Color(0xFF8C7B60),
    ink: Color(0xFF2E2B26),
    seat: Color(0xFFF1EBDD),
    surface: Color(0xFFFAF7F0),
    border: Color(0xFFD9D0C0),
    text: Color(0xFF232A22),
    textSecondary: Color(0xFF524F49),
    textMuted: Color(0xFF757168),
    accent: Color(0xFF9AAA8C),
    accentText: Color(0xFF33462C),
    failure: Color(0xFF9C4A35),
    warning: Color(0xFFA0642B),
    selection: Color(0xFFEFE3CC),
    matcha: Color(0xFF7D9A43),
    hollow: Color(0xFFE6DECF),
    lacquer: Color(0xFF33312C),
    vermilion: Color(0xFF8A3B2C),
    seriesA: Color(0xFF7D9A43),
    seriesB: Color(0xFF2B5C8C),
    seriesC: Color(0xFFB5652A),
  );

  static const ChaPalette night = ChaPalette(
    brightness: Brightness.dark,
    paper: Color(0xFF191C18),
    fiber: Color(0xFFB8AE97),
    ink: Color(0xFFE6E1D3),
    seat: Color(0xFF2F352D),
    surface: Color(0xFF262B25),
    border: Color(0xFF3A4138),
    text: Color(0xFFE3E6DC),
    textSecondary: Color(0xFFB4B8AC),
    textMuted: Color(0xFF959A8D),
    accent: Color(0xFF8FA27E),
    accentText: Color(0xFFC9DDB6),
    failure: Color(0xFFE09378),
    warning: Color(0xFFE0A35C),
    selection: Color(0xFF4A4333),
    matcha: Color(0xFF8DAC52),
    hollow: Color(0xFF1C201B),
    lacquer: Color(0xFF66645B),
    vermilion: Color(0xFFA65240),
    seriesA: Color(0xFF8DAC52),
    seriesB: Color(0xFF5796CF),
    seriesC: Color(0xFFC77F3A),
  );
}
