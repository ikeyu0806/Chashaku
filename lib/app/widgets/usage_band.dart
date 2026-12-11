import 'package:material_ui/material_ui.dart';

import '../../features/ledger/models.dart';
import '../../features/ledger/period.dart';
import '../../features/limits/widgets/limit_card.dart';
import '../../shared/theme/palette.dart';
import '../../shared/utils/format.dart';
import '../../shared/widgets/figure.dart';
import '../../shared/widgets/paper_sheet.dart';
import '../meter.dart';

/// What is left of the plan's limits, and today's use.
class UsageBand extends StatelessWidget {
  const UsageBand({super.key, required this.meter, required this.now});

  final Meter meter;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    final m = meter;
    final limits = m.limits;
    Widget used(String label, String from) {
      final t = m.ledger.since(from);
      return PaperSheet(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        Figure(label, formatCount(t.output), [
          '応答 ${formatCount(t.replies)} 件',
        ]),
      );
    }

    final cards = [
      // Accounts billed by use have no limits; show more of the use instead.
      if (m.unlimited) ...[
        used('7日間の出力トークン', Period.week.from(now)!),
        used('今月の出力トークン', dayOf(DateTime(now.year, now.month))),
      ] else ...[
        LimitCard(
          label: '5時間枠',
          limits: limits,
          window: limits?.fiveHour,
          left: limits?.fiveHourLeft(now),
          lacquer: p.lacquer,
          now: now,
        ),
        LimitCard(
          label: '週枠',
          limits: limits,
          window: limits?.week,
          left: limits?.weekLeft(now),
          lacquer: p.vermilion,
          now: now,
          more: [
            for (final name in limits?.others.keys ?? const <String>[])
              if (limits!.otherLeft(name, now) case final left?)
                '$name 残り $left%',
          ],
        ),
      ],
      used('今日の出力トークン', dayOf(now)),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in cards.indexed) ...[
          if (c.$1 > 0) const SizedBox(width: 12),
          Expanded(child: c.$2),
        ],
      ],
    );
  }
}
