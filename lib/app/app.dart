import 'package:material_ui/material_ui.dart';

import '../features/ledger/period.dart';
import '../features/ledger/widgets/ledger_view.dart';
import '../shared/theme/palette.dart';
import '../shared/theme/theme.dart';
import '../shared/utils/format.dart';
import '../shared/widgets/washi.dart';
import 'meter.dart';
import 'widgets/usage_band.dart';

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
  LedgerPage _page = LedgerPage.overview;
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
                  child: SizedBox(
                    height: 132,
                    child: UsageBand(meter: widget.meter, now: now),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final page in LedgerPage.values) ...[
                        _tabButton(p, page),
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
                    child: LedgerView(
                      ledger: widget.meter.ledger,
                      page: _page,
                      period: _period,
                      now: now,
                      home: widget.home,
                      loading: widget.meter.updatedAt == null,
                    ),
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

  Widget _tabButton(ChaPalette p, LedgerPage page) {
    final active = _page == page;
    return InkWell(
      onTap: () => setState(() => _page = page),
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
          page.label,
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
