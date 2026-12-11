import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/palette.dart';
import '../../../shared/theme/theme.dart';
import '../../../shared/utils/format.dart';
import '../models.dart';

Color familyColor(ChaPalette p, ModelFamily f) => switch (f) {
  ModelFamily.opus => p.seriesA,
  ModelFamily.sonnet => p.seriesB,
  ModelFamily.haiku => p.seriesC,
  ModelFamily.other => p.textMuted,
};

String familyName(ModelFamily f) => switch (f) {
  ModelFamily.opus => 'Opus',
  ModelFamily.sonnet => 'Sonnet',
  ModelFamily.haiku => 'Haiku',
  ModelFamily.other => 'その他',
};

/// Output tokens per day, stacked by model family, ending today.
class DailyChart extends StatelessWidget {
  const DailyChart({
    super.key,
    required this.byDay,
    required this.today,
    required this.days,
  });

  final Map<String, Map<ModelFamily, int>> byDay;
  final DateTime today;
  final int days;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    final dates = [
      for (var i = days - 1; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i),
    ];
    final values = [
      for (final d in dates) byDay[dayOf(d)] ?? const <ModelFamily, int>{},
    ];
    int sum(Map<ModelFamily, int> v) => v.values.fold(0, (a, b) => a + b);
    final top = values.map(sum).fold(0, math.max);
    final seen = [
      for (final f in ModelFamily.values)
        if (values.any((v) => (v[f] ?? 0) > 0)) f,
    ];
    final labelEvery = (days / 10).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '日別の出力トークン',
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
            for (final f in seen) ...[
              const SizedBox(width: 14),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: familyColor(p, f),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                familyName(f),
                style: TextStyle(fontSize: 11.5, color: p.textMuted),
              ),
            ],
            const Spacer(),
            Text(
              '最大 ${formatCount(top)}',
              style: monoStyle(p.textMuted, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Divider(height: 1, color: p.border),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final v in values.indexed)
                  Expanded(
                    child: Tooltip(
                      message: _readout(dates[v.$1], v.$2, sum(v.$2)),
                      child: _column(p, v.$2, top, box.maxHeight),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: p.border),
        const SizedBox(height: 4),
        SizedBox(
          height: 16,
          child: Row(
            children: [
              for (final d in dates.indexed)
                Expanded(
                  child: (days - 1 - d.$1) % labelEvery != 0
                      ? const SizedBox()
                      : OverflowBox(
                          minWidth: 0,
                          maxWidth: 60,
                          child: Text(
                            '${d.$2.month}/${d.$2.day}',
                            textAlign: TextAlign.center,
                            style: monoStyle(p.textMuted, fontSize: 10.5),
                          ),
                        ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _readout(DateTime d, Map<ModelFamily, int> v, int total) => [
    '${d.month}/${d.day}  ${formatCount(total)}',
    for (final f in ModelFamily.values)
      if ((v[f] ?? 0) > 0) '${familyName(f)}  ${formatCount(v[f]!)}',
  ].join('\n');

  Widget _column(
    ChaPalette p,
    Map<ModelFamily, int> v,
    int top,
    double height,
  ) {
    final parts = [
      for (final f in ModelFamily.values.reversed)
        if ((v[f] ?? 0) > 0) f,
    ];
    final room = math.max(0.0, height - 14);
    return ColoredBox(
      color: Colors.transparent, // the whole column answers to the pointer
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in parts.indexed)
                  Container(
                    height: math.max(1, room * v[f.$2]! / top),
                    margin: EdgeInsets.only(top: f.$1 == 0 ? 0 : 1.5),
                    decoration: BoxDecoration(
                      color: familyColor(p, f.$2),
                      borderRadius: f.$1 == 0
                          ? const BorderRadius.vertical(top: Radius.circular(3))
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
