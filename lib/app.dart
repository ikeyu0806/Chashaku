import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'theme/palette.dart';
import 'theme/theme.dart';
import 'usage/ledger.dart';
import 'usage/limits.dart';
import 'usage/meter.dart';
import 'usage/models.dart';
import 'widgets/daily_chart.dart';
import 'widgets/natsume.dart';
import 'widgets/rank_list.dart';
import 'widgets/washi.dart';

class ChashakuApp extends StatelessWidget {
  const ChashakuApp({super.key, required this.meter, this.home = ''});

  final Meter meter;

  /// The home folder, shortened to `~` in paths.
  final String home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chashaku',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(ChaPalette.day),
      darkTheme: buildTheme(ChaPalette.night),
      home: Room(meter: meter, home: home),
    );
  }
}

enum Period {
  today('今日', 1),
  week('7日間', 7),
  month('30日間', 30),
  all('全期間', null);

  const Period(this.label, this.days);

  final String label;
  final int? days;

  /// The first day of the period ending at [now]; null for everything.
  String? from(DateTime now) => days == null
      ? null
      : dayOf(DateTime(now.year, now.month, now.day - days! + 1));
}

/// The whole window: the title strip, the limits and today, and below them the
/// overview, the projects, the tools or the sessions.
class Room extends StatefulWidget {
  const Room({super.key, required this.meter, required this.home});

  final Meter meter;
  final String home;

  @override
  State<Room> createState() => _RoomState();
}

class _RoomState extends State<Room> {
  static const _tabs = ['概要', 'プロジェクト', 'ツール', 'セッション'];

  int _tab = 0;
  Period _period = Period.week;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Washi(
        color: p.paper,
        fiber: p.fiber,
        child: ListenableBuilder(
          listenable: widget.meter,
          builder: (context, _) {
            final now = DateTime.now();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titleStrip(p),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: SizedBox(height: 132, child: _band(p, now)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final t in _tabs.indexed) ...[
                        _tabButton(p, t.$1, t.$2),
                        const SizedBox(width: 20),
                      ],
                      const Spacer(),
                      for (final period in Period.values)
                        _periodButton(p, period),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _page(p, now),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _titleStrip(ChaPalette p) {
    final m = widget.meter;
    final t = m.updatedAt;
    return WindowDragArea(
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            const SizedBox(width: 84), // the traffic lights
            Text(
              'Chashaku',
              style: minchoStyle(
                p.ink,
                fontSize: 16,
                weight: FontWeight.w600,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              m.account?.label ?? '',
              style: TextStyle(fontSize: 11.5, color: p.textMuted),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                m.error ?? '',
                maxLines: 1,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: p.failure),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              t == null ? '読み込み中…' : '${formatMoment(t)} 更新',
              style: monoStyle(p.textMuted, fontSize: 11),
            ),
            IconButton(
              tooltip: '更新',
              iconSize: 15,
              color: p.textMuted,
              visualDensity: VisualDensity.compact,
              onPressed: m.busy ? null : m.refreshAll,
              icon: const Icon(Icons.refresh),
            ),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }

  /// A sheet of paper laid on the washi, like Sumidemae's.
  Widget _paper(ChaPalette p, Widget child, {EdgeInsets? padding}) {
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.25 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _band(ChaPalette p, DateTime now) {
    final m = widget.meter;
    final limits = m.limits;
    Widget used(String label, String from) {
      final t = m.ledger.since(from);
      return _paper(
        p,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        _figure(p, label, formatCount(t.output), [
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
        _limit(
          p,
          '5時間枠',
          limits,
          limits?.fiveHour,
          limits?.fiveHourLeft(now),
          p.lacquer,
          now,
        ),
        _limit(
          p,
          '週枠',
          limits,
          limits?.week,
          limits?.weekLeft(now),
          p.vermilion,
          now,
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

  Widget _limit(
    ChaPalette p,
    String label,
    PlanLimits? limits,
    LimitWindow? window,
    int? left,
    Color lacquer,
    DateTime now, {
    List<String> more = const [],
  }) {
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
      child: _paper(
        p,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        Row(
          children: [
            Expanded(
              child: _figure(p, label, left == null ? '—' : '残り $left%', [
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

  Widget _figure(
    ChaPalette p,
    String label,
    String value,
    List<String> notes, {
    Color? color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: minchoStyle(
            p.ink,
            fontSize: 14,
            weight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
        const Spacer(),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: monoStyle(
              color ?? p.text,
              fontSize: 26,
              weight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 2),
        for (final note in notes)
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: color ?? p.textMuted),
          ),
      ],
    );
  }

  Widget _page(ChaPalette p, DateTime now) {
    final ledger = widget.meter.ledger;
    final from = _period.from(now);
    final empty = widget.meter.updatedAt == null ? '読み込み中…' : 'この期間の記録はありません';
    return switch (_tab) {
      0 => _overview(p, ledger, now, from, empty),
      1 => _paper(
        p,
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
      2 => _paper(
        p,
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
      _ => _paper(
        p,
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
          child: _paper(
            p,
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
          child: _paper(
            p,
            RankList(
              label: 'モデル（${_period.label}）',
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
    switch (_period) {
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
      : path == widget.home
      ? 'ホーム'
      : path.split('/').last;

  String _shorten(String path) =>
      widget.home.isNotEmpty && path.startsWith('${widget.home}/')
      ? '~${path.substring(widget.home.length)}'
      : path;

  /// `mcp__server__tool` → the tool, and the server it belongs to.
  (String, String) _toolName(String name) {
    final parts = name.split('__');
    if (parts.length < 3 || parts.first != 'mcp') return (name, '');
    return (parts.sublist(2).join('__'), parts[1]);
  }

  Widget _tabButton(ChaPalette p, int index, String label) {
    final active = _tab == index;
    return InkWell(
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? p.ink : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: minchoStyle(
            active ? p.ink : p.textMuted,
            fontSize: 15,
            weight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Widget _periodButton(ChaPalette p, Period period) {
    final active = _period == period;
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: () => setState(() => _period = period),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? p.selection : null,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          period.label,
          style: TextStyle(
            fontSize: 12,
            color: active ? p.text : p.textMuted,
            fontWeight: active ? FontWeight.w500 : null,
          ),
        ),
      ),
    );
  }
}
