import 'package:chashaku/app/app.dart';
import 'package:chashaku/features/limits/claude_cli.dart';
import 'package:chashaku/features/ledger/ledger.dart';
import 'package:chashaku/features/limits/limits.dart';
import 'package:chashaku/app/meter.dart';
import 'package:chashaku/features/ledger/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Meter sample() {
  final now = DateTime.now();
  final ms = now.millisecondsSinceEpoch;
  return Meter(const Places(transcripts: '', limits: '', ledger: ''))
    ..updatedAt = now
    ..limits = PlanLimits(
      at: now,
      fiveHour: const LimitWindow(12),
      week: const LimitWindow(91),
      others: const {'Sonnet': LimitWindow(5)},
    )
    ..ledger = Ledger([
      Transcript(
        key: 's1.jsonl',
        stamp: const Stamp(1, 1),
        first: ms,
        last: ms,
        buckets: [
          Bucket(
            dayOf(now),
            '/Users/me/workspace/garden',
            'claude-opus-5-5',
            Tokens(replies: 3, output: 108189, cacheRead: 5000000),
          ),
        ],
        tools: [ToolUse(dayOf(now), 'mcp__browser__click', 4)],
        pullRequests: ['o/r#12'],
      ),
    ]);
}

void main() {
  testWidgets('shows the numbers on every tab', (tester) async {
    await tester.binding.setSurfaceSize(const Size(820, 560)); // the smallest
    await tester.pumpWidget(ChashakuApp(meter: sample(), home: '/Users/me'));
    expect(find.text('残り 88%'), findsOneWidget);
    expect(find.text('残り 9%'), findsOneWidget);
    expect(find.textContaining('残りわずか'), findsOneWidget);
    expect(find.text('Sonnet 残り 95%'), findsOneWidget);
    expect(find.text('Opus 5.5'), findsOneWidget);

    await tester.tap(find.text('プロジェクト'));
    await tester.pump();
    expect(find.textContaining('garden   ~/workspace/garden'), findsOneWidget);

    await tester.tap(find.text('ツール'));
    await tester.pump();
    expect(find.textContaining('click'), findsOneWidget);

    await tester.tap(find.text('セッション'));
    await tester.pump();
    expect(find.textContaining('o/r#12'), findsOneWidget);
  });

  testWidgets('lines up in a large window too', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    await tester.pumpWidget(ChashakuApp(meter: sample()));
    final today = DateTime.now();
    expect(find.text('${today.month}/${today.day}'), findsOneWidget);
    expect(
      tester.getTopRight(find.text('出力')).dx,
      tester.getTopRight(find.text('10.8万').last).dx,
    );
  });

  testWidgets('shows use instead of limits where use is billed', (t) async {
    final meter = sample()
      ..unlimited = true
      ..account = const Account(subscription: false);
    await t.pumpWidget(ChashakuApp(meter: meter));
    expect(find.text('5時間枠'), findsNothing);
    expect(find.text('今月の出力トークン'), findsOneWidget);
    expect(find.text('API'), findsOneWidget);
  });

  testWidgets('shows the spend against its limit', (t) async {
    final now = DateTime.now();
    final meter = sample()
      ..unlimited = true
      ..account = const Account(subscription: true, plan: 'enterprise')
      ..spend = SpendLimit(
        at: now,
        used: 31412,
        limit: 50000,
        utilization: 62.8,
        currency: 'USD',
      );
    await t.pumpWidget(ChashakuApp(meter: meter));
    expect(find.text('支出上限'), findsOneWidget);
    expect(find.text('残り 37%'), findsOneWidget);
    expect(find.textContaining(r'63% 使用（$314.12 / $500.00）'), findsOneWidget);
    expect(find.text('今月の出力トークン'), findsNothing);

    meter.spend = SpendLimit(at: now, used: 1200, currency: 'USD');
    await t.pumpWidget(ChashakuApp(meter: meter));
    expect(find.text('今月の支出'), findsOneWidget);
    expect(find.text(r'$12.00'), findsOneWidget);

    meter
      ..unlimited = false
      ..spend = SpendLimit(at: now, used: 100, limit: 1000, currency: 'USD');
    await t.pumpWidget(ChashakuApp(meter: meter));
    expect(find.textContaining('支出上限 10% 使用'), findsOneWidget);
  });

  testWidgets('says when the limits are reset', (tester) async {
    final now = DateTime.now();
    final meter = sample()
      ..limits = PlanLimits(
        at: now,
        fiveHour: LimitWindow(12, resetsAt: now.add(const Duration(hours: 2))),
      );
    await tester.pumpWidget(ChashakuApp(meter: meter));
    expect(find.textContaining('リセット'), findsOneWidget);
    expect(find.text('取得できません'), findsOneWidget); // the week
  });

  testWidgets('stands empty without data', (tester) async {
    final meter = Meter(const Places(transcripts: '', limits: '', ledger: ''))
      ..updatedAt = DateTime.now()
      ..error = 'Claude Code のログが見つかりません';
    await tester.pumpWidget(ChashakuApp(meter: meter));
    expect(find.text('Claude Code のログが見つかりません'), findsOneWidget);
    expect(find.text('取得できません'), findsNWidgets(2));
    expect(find.text('この期間の記録はありません'), findsOneWidget);
  });
}
