import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/palette.dart';

/// 棗: a lacquered tea caddy, cut open to show how much matcha is left.
class NatsumePainter extends CustomPainter {
  NatsumePainter({
    required this.level,
    required this.lacquer,
    required this.palette,
  });

  /// 0–1, or null when unknown: then the caddy is drawn empty and dashed.
  final double? level;
  final Color lacquer;
  final ChaPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 64) < (size.height / 72)
        ? size.width / 64
        : size.height / 72;
    canvas.translate(
      (size.width - 64 * scale) / 2,
      (size.height - 72 * scale) / 2,
    );
    canvas.scale(scale);

    // Rounded shoulders, narrowing towards the foot.
    final body = Path()
      ..moveTo(8, 24)
      ..lineTo(8, 40)
      ..cubicTo(8, 58, 18, 66, 24, 67)
      ..lineTo(40, 67)
      ..cubicTo(46, 66, 56, 58, 56, 40)
      ..lineTo(56, 24)
      ..close();
    final lid = Path()
      ..moveTo(6, 22)
      ..cubicTo(6, 8, 18, 5, 32, 5)
      ..cubicTo(46, 5, 58, 8, 58, 22)
      ..close();
    final fill = Paint();

    canvas.drawPath(body, fill..color = palette.hollow);
    final l = level;
    if (l != null && l > 0) {
      final top = 67 - 41 * l.clamp(0.0, 1.0);
      canvas.save();
      canvas.clipPath(body);
      // A soft mound, as powder lies.
      canvas.drawPath(
        Path()
          ..moveTo(0, top + 2)
          ..quadraticBezierTo(32, top - 4, 64, top + 2)
          ..lineTo(64, 72)
          ..lineTo(0, 72)
          ..close(),
        fill..color = palette.matcha,
      );
      canvas.restore();
    }
    final faded = l == null ? 0.4 : 1.0;
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = lacquer.withValues(alpha: faded),
    );
    canvas.drawPath(lid, fill..color = lacquer.withValues(alpha: faded));
    // A touch of light on the lacquer.
    canvas.drawPath(
      Path()
        ..moveTo(14, 16)
        ..quadraticBezierTo(18, 10, 28, 9),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.3),
    );
  }

  @override
  bool shouldRepaint(NatsumePainter old) =>
      old.level != level || old.lacquer != lacquer || old.palette != palette;
}
