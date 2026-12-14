import 'dart:convert';

import 'package:chashaku/features/limits/claude_cli.dart';
import 'package:chashaku/features/limits/limits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('limits from the app file: latest sample, until its window passed', () {
    final at = DateTime(2026, 12, 10, 9);
    final ms = at.millisecondsSinceEpoch;
    final l = PlanLimits.parseHistory(
      jsonEncode({
        'version': 2,
        'samples': [
          {
            't': ms,
            'u': {'fh': 12, 'sd': 40},
          },
          {
            't': ms - 1000,
            'u': {'fh': 99, 'sd': 99},
          },
        ],
      }),
    )!;
    final soon = at.add(const Duration(hours: 1));
    expect(l.fiveHourLeft(soon), 88);
    expect(l.weekLeft(soon), 60);
    final later = at.add(const Duration(hours: 5));
    expect(l.fiveHourLeft(later), isNull);
    expect(l.weekLeft(later), 60);
    expect(l.weekLeft(at.add(const Duration(days: 7))), isNull);
    expect(PlanLimits.parseHistory('[]'), isNull);
    expect(PlanLimits.parseHistory('{'), isNull);
  });

  const usage = '''
You are currently using your subscription to power your Claude Code usage

Current session: 43% used · resets Dec 10 at 9:10pm (Asia/Tokyo)
Current week (all models): 13% used · resets Dec 17 at 2am (Asia/Tokyo)
Current week (Sonnet only): 5% used

What's contributing to your usage?
  67%  Start fresh when you switch tasks · run /clear
''';
  final now = DateTime(2026, 12, 10, 16, 50);

  test('limits from /usage, until they are reset', () {
    final l = PlanLimits.parseUsage(usage, now);
    expect(l.fiveHour!.resetsAt, DateTime(2026, 12, 10, 21, 10));
    expect(l.week!.resetsAt, DateTime(2026, 12, 17, 2));
    expect(l.fiveHourLeft(now), 57);
    expect(l.weekLeft(now), 87);
    expect(l.otherLeft('Sonnet only', now), 95);
    expect(l.fiveHourLeft(DateTime(2026, 12, 10, 21, 10)), isNull);
    expect(PlanLimits.parseUsage('something else', now).isEmpty, isTrue);
  });

  test('reset times', () {
    DateTime? at(String s, DateTime now) => PlanLimits.parseReset(s, now);
    expect(at('9:10pm (Asia/Tokyo)', now), DateTime(2026, 12, 10, 21, 10));
    expect(at('2am', now), DateTime(2026, 12, 11, 2));
    expect(at('Dec 10 at 12am', now), DateTime(2026, 12, 10));
    expect(at('Jan 2 at 12pm', now), DateTime(2027, 1, 2, 12));
    expect(at('soon', now), isNull);
  });

  group('the claude command', () {
    String status({String method = 'claude.ai', String plan = 'pro'}) =>
        jsonEncode({
          'loggedIn': true,
          'authMethod': method,
          'apiProvider': 'firstParty',
          'subscriptionType': plan,
        });

    /// The stream of `/usage`, cut down to what Chashaku reads.
    String answer(String text, {int turns = 0, Object? extra}) => [
      jsonEncode({'type': 'system', 'subtype': 'init'}),
      jsonEncode({
        'type': 'assistant',
        if (extra != null)
          'usage_report': {
            'rate_limits': {'limits': [], 'extra_usage': extra},
          },
      }),
      jsonEncode({
        'type': 'result',
        'is_error': false,
        'num_turns': turns,
        'result': text,
      }),
    ].join('\n');
    ClaudeCli cli(String? auth, String? usage, [List<String>? calls]) =>
        ClaudeCli(
          home: '/Users/me',
          find: () async => '/bin/claude',
          run: (_, args) async {
            calls?.add(args.first);
            return args.first == 'auth' ? auth : usage;
          },
        );

    test('gives the limits of a plan', () async {
      final r = (await cli(status(), answer(usage)).read())!;
      expect(r.account!.label, 'Pro');
      expect(r.limits!.fiveHour!.used, 43);
      expect(r.unlimited, isFalse);
    });

    test('does not look for limits where use is billed', () async {
      final calls = <String>[];
      final r = (await cli(
        status(method: 'api_key'),
        answer(usage),
        calls,
      ).read())!;
      expect(r.unlimited, isTrue);
      expect(calls, ['auth']);
    });

    test('tells a usage-based plan from a failure', () async {
      final auth = status(plan: 'enterprise');
      expect((await cli(auth, answer('')).read())!.unlimited, isTrue);
      expect((await cli(auth, null).read())!.unlimited, isFalse);
      expect((await cli(auth, answer(usage)).read())!.unlimited, isFalse);
      expect((await cli(status(), answer('')).read())!.unlimited, isFalse);
    });

    test('gives the spend against a limit of the user\'s own', () async {
      final auth = status(plan: 'enterprise');
      Map<String, Object?> extra({Object? limit = 50000, Object? used}) => {
        'is_enabled': true,
        'monthly_limit': limit,
        'used_credits': used ?? 31412,
        'utilization': limit == null ? null : 62.8,
        'currency': 'usd',
      };
      final r = (await cli(auth, answer('', extra: extra())).read())!;
      expect(r.unlimited, isTrue);
      final s = r.spend!;
      expect(
        (s.used, s.limit, s.currency, s.usedPercent),
        (31412, 50000, 'USD', 63),
      );
      expect(s.left(s.at), 37);
      expect(s.left(DateTime(s.at.year, s.at.month + 1)), isNull);

      final open = (await cli(
        auth,
        answer('', extra: extra(limit: null)),
      ).read())!;
      expect((open.spend!.used, open.spend!.usedPercent), (31412, null));

      final off = {'is_enabled': false, 'monthly_limit': null};
      expect((await cli(auth, answer('', extra: off)).read())!.spend, isNull);
      expect(
        (await cli(auth, answer('', extra: extra(used: 'x'))).read())!.spend,
        isNull,
      );
      expect((await cli(auth, answer('')).read())!.spend, isNull);
    });

    test('works out the share of a limit it was not told', () {
      final s = SpendLimit.parse({
        'is_enabled': true,
        'monthly_limit': 1000,
        'used_credits': 1500,
      }, DateTime(2026, 12, 14))!;
      expect((s.usedPercent, s.left(DateTime(2026, 12, 31))), (150, 0));
    });

    test('stops asking once /usage reached the model', () async {
      final calls = <String>[];
      final c = cli(status(), answer('Hello!', turns: 1), calls);
      expect((await c.read())!.limits, isNull);
      await c.read();
      expect(calls, ['auth', '-p', 'auth']);
    });

    test('survives nonsense and a missing command', () async {
      expect((await cli('?', '?').read())!.account, isNull);
      expect((await cli(status(), '[]').read())!.limits, isNull);
      expect(await ClaudeCli.runProgram('/no/such/program', []), isNull);
      expect(
        await ClaudeCli.runProgram('/bin/sleep', [
          '20',
        ], timeout: const Duration(milliseconds: 100)),
        isNull,
      );
    });
  });
}
