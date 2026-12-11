import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/palette.dart';
import '../../../shared/utils/format.dart';
import '../../../shared/widgets/paper_sheet.dart';
import '../ledger.dart';
import '../models.dart';
import '../period.dart';
import 'daily_chart.dart';
import 'rank_list.dart';

enum LedgerPage {
  overview('概要'),
  projects('プロジェクト'),
  tools('ツール'),
  sessions('セッション');

  const LedgerPage(this.label);

  final String label;
}

/// The use of a period: an overview, or by project, tool or session.
class LedgerView extends StatelessWidget {
  const LedgerView({
    super.key,
    required this.ledger,
    required this.page,
    required this.period,
    required this.now,
    required this.home,
    required this.loading,
  });

  final Ledger ledger;
  final LedgerPage page;
  final Period period;
  final DateTime now;

  /// The home folder, shortened to `~` in paths.
  final String home;

  /// Nothing has been read yet.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    final from = period.from(now);
    final empty = loading ? '読み込み中…' : 'この期間の記録はありません';
    return switch (page) {
      LedgerPage.overview => _overview(p, ledger, now, from, empty),
      LedgerPage.projects => PaperSheet(
        RankList(
          label: 'プロジェクト',
          columns: const ['応答', '出力', 'キャッシュ'],
          empty: empty,
          rows: [
            for (final e in _byOutput(
              ledger.totals((b) => b.project, from: from),
            ))
              RankRow(
                name: _projectName(e.key),
                note: _shorten(e.key),
                value: e.value.output,
                cells: _tokenCells(e.value),
                color: p.matcha,
              ),
          ],
        ),
      ),
      LedgerPage.tools => PaperSheet(
        RankList(
          label: 'ツール',
          columns: const ['回数'],
          empty: empty,
          rows: [
            for (final e
                in ledger.toolCounts(from: from).entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value)))
              RankRow(
                name: _toolName(e.key).$1,
                note: _toolName(e.key).$2,
                value: e.value,
                cells: [formatCount(e.value)],
                color: p.matcha,
              ),
          ],
        ),
      ),
      LedgerPage.sessions => PaperSheet(
        RankList(
          label: 'セッション（最後の応答が新しい順）',
          columns: const ['応答', '出力', 'キャッシュ'],
          empty: empty,
          bars: false,
          rows: [
            for (final s in ledger.sessions(from: from))
              RankRow(
                name: formatMoment(DateTime.fromMillisecondsSinceEpoch(s.last)),
                note: [_projectName(s.project), ...s.pullRequests].join('  '),
                value: s.tokens.output,
                cells: _tokenCells(s.tokens),
              ),
          ],
        ),
      ),
    };
  }

  Widget _overview(
    ChaPalette p,
    Ledger ledger,
    DateTime now,
    String? from,
    String empty,
  ) {
    final models = _byOutput(
      ledger.totals((b) => modelId(b.model), from: from),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: PaperSheet(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            DailyChart(
              byDay: ledger.outputByDay(),
              today: now,
              days: _chartDays(ledger, now),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: 4,
          child: PaperSheet(
            RankList(
              label: 'モデル（${period.label}）',
              columns: const ['応答', '出力', 'キャッシュ'],
              empty: empty,
              rows: [
                for (final e in models)
                  RankRow(
                    name: modelName(e.key),
                    value: e.value.output,
                    cells: _tokenCells(e.value),
                    color: familyColor(p, familyOf(e.key)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Two weeks at least and sixty days at most, whatever the period: a trend
  /// needs some room.
  int _chartDays(Ledger ledger, DateTime now) {
    switch (period) {
      case Period.today || Period.week:
        return 14;
      case Period.month:
        return 30;
      case Period.all:
        final first = ledger.firstDay;
        if (first == null) return 14;
        final d = DateTime.parse(first);
        final n =
            DateTime.utc(
              now.year,
              now.month,
              now.day,
            ).difference(DateTime.utc(d.year, d.month, d.day)).inDays +
            1;
        return n.clamp(14, 60);
    }
  }

  List<MapEntry<String, Tokens>> _byOutput(Map<String, Tokens> totals) =>
      totals.entries.toList()
        ..sort((a, b) => b.value.output.compareTo(a.value.output));

  List<String> _tokenCells(Tokens t) => [
    formatCount(t.replies),
    formatCount(t.output),
    formatCount(t.cacheRead + t.cacheWrite),
  ];

  String _projectName(String path) => path.isEmpty
      ? '不明'
      : path == home
      ? 'ホーム'
      : path.split('/').last;

  String _shorten(String path) => home.isNotEmpty && path.startsWith('$home/')
      ? '~${path.substring(home.length)}'
      : path;

  /// `mcp__server__tool` → the tool, and the server it belongs to.
  (String, String) _toolName(String name) {
    final parts = name.split('__');
    if (parts.length < 3 || parts.first != 'mcp') return (name, '');
    return (parts.sublist(2).join('__'), parts[1]);
  }
}
