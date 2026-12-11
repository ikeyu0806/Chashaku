import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/palette.dart';
import '../../../shared/utils/format.dart';
import '../../../shared/widgets/figure.dart';
import '../../../shared/widgets/paper_sheet.dart';
import '../limits.dart';
import 'natsume.dart';

/// How much of one limit of the plan is left.
class LimitCard extends StatelessWidget {
  const LimitCard({
    super.key,
    required this.label,
    required this.limits,
    required this.window,
    required this.left,
    required this.lacquer,
    required this.now,
    this.more = const [],
  });

  final String label;
  final PlanLimits? limits;
  final LimitWindow? window;

  /// Percent left; null when unknown.
  final int? left;

  /// The colour of the caddy.
  final Color lacquer;
  final DateTime now;

  /// Notes on other limits.
  final List<String> more;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    // Locals, so that null checks promote them.
    final limits = this.limits;
    final window = this.window;
    final left = this.left;
    final state = left == null
        ? (null, '')
        : left <= 10
        ? (p.failure, '残りわずか・')
        : left <= 25
        ? (p.warning, '少なめ・')
        : (null, '');
    final reset = window?.resetsAt;
    final ago = limits == null ? '' : formatAgo(limits.at, now);
    // Ten minutes is two missed readings: time to say that it is old.
    final old = limits != null && now.difference(limits.at).inMinutes >= 10;
    final note = limits == null || window == null
        ? '取得できません'
        : left == null
        ? '最終取得 $ago'
        : reset == null || old
        ? '${state.$2}$agoの値'
        : '${state.$2}${formatMoment(reset)} リセット';
    return Tooltip(
      message: limits == null ? 'Claude Code から取得できませんでした' : '$agoに取得しました',
      waitDuration: const Duration(milliseconds: 600),
      child: PaperSheet(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        Row(
          children: [
            Expanded(
              child: Figure(label, left == null ? '—' : '残り $left%', [
                note,
                if (more.isNotEmpty) more.join('・'),
              ], color: state.$1),
            ),
            SizedBox(
              width: 84,
              child: CustomPaint(
                painter: NatsumePainter(
                  level: left == null ? null : left / 100,
                  lacquer: lacquer,
                  palette: p,
                ),
                size: Size.infinite,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
