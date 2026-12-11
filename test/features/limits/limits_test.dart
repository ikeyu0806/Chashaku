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
    String answer(String text, {int turns = 0}) =>
        jsonEncode({'is_error': false, 'num_turns': turns, 'result': text});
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
