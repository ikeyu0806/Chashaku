import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/palette.dart';
import '../../../shared/theme/theme.dart';

class RankRow {
  const RankRow({
    required this.name,
    required this.value,
    required this.cells,
    this.note = '',
    this.color,
  });

  final String name;
  final String note;

  /// What the bar shows.
  final int value;

  /// One text for each of [RankList.columns].
  final List<String> cells;
  final Color? color;
}

/// Rows with a bar for how each compares to the largest.
class RankList extends StatelessWidget {
  const RankList({
    super.key,
    required this.label,
    required this.columns,
    required this.rows,
    required this.empty,
    this.bars = true,
  });

  final String label;
  final List<String> columns;
  final List<RankRow> rows;

  /// Shown when there are no rows.
  final String empty;
  final bool bars;

  static const _cell = 92.0;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    if (rows.isEmpty) {
      return Center(
        child: Text(empty, style: TextStyle(color: p.textMuted)),
      );
    }
    final top = rows.map((r) => r.value).reduce((a, b) => a > b ? a : b);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                ),
              ),
              for (final c in columns)
                SizedBox(
                  width: _cell,
                  child: Text(
                    c,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 11.5, color: p.textMuted),
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: p.border),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => _Row(
              row: rows[i],
              share: !bars || top == 0 ? null : rows[i].value / top,
              palette: p,
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({required this.row, required this.share, required this.palette});

  final RankRow row;
  final double? share;
  final ChaPalette palette;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette, r = widget.row;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        color: _hover ? p.seat : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: r.name,
                      style: TextStyle(fontSize: 13, color: p.text),
                      children: [
                        if (r.note.isNotEmpty)
                          TextSpan(
                            text: '   ${r.note}',
                            style: TextStyle(fontSize: 11, color: p.textMuted),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final c in r.cells)
                  SizedBox(
                    width: RankList._cell,
                    child: Text(
                      c,
                      textAlign: TextAlign.right,
                      style: monoStyle(p.textSecondary, fontSize: 12),
                    ),
                  ),
              ],
            ),
            if (widget.share case final share?) ...[
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: share.clamp(0.002, 1),
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: r.color ?? p.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
