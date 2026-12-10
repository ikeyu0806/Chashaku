import 'dart:convert';
import 'dart:io';

import 'package:chashaku/usage/claude_cli.dart';
import 'package:chashaku/usage/ledger.dart';
import 'package:chashaku/usage/limits.dart';
import 'package:chashaku/usage/models.dart';
import 'package:chashaku/usage/scanner.dart';
import 'package:chashaku/usage/transcript.dart';
import 'package:flutter_test/flutter_test.dart';

String reply(
  String id, {
  int output = 10,
  String model = 'claude-opus-5-5',
  String cwd = '/tmp/nowhere',
  DateTime? at,
  List<String> tools = const [],
}) => jsonEncode({
  'type': 'assistant',
  'timestamp': (at ?? DateTime(2026, 12, 10, 12)).toUtc().toIso8601String(),
  'cwd': cwd,
  'message': {
    'id': id,
    'model': model,
    'usage': {
      'input_tokens': 1,
      'output_tokens': output,
      'cache_read_input_tokens': 5,
      'cache_creation_input_tokens': 2,
    },
    'content': [
      for (final t in tools) {'type': 'tool_use', 'id': '$id-$t', 'name': t},
    ],
  },
});

Transcript parse(
  List<String> lines, {
  String key = 's1.jsonl',
  Stamp stamp = const Stamp(1, 1),
}) {
  final p = TranscriptParser(projectOf: (c) => c);
  lines.forEach(p.add);
  return p.finish(key, stamp);
}

void main() {
  late Directory tmp;
  setUp(
    () => tmp = Directory(
      Directory.systemTemp
          .createTempSync('chashaku')
          .resolveSymbolicLinksSync(),
    ),
  );
  tearDown(() => tmp.deleteSync(recursive: true));

  test('counts a reply once however many lines it spans', () {
    final t = parse([
      reply('a', tools: ['Bash']),
      reply('a', tools: ['Read']),
      reply('a', tools: ['Read']),
      reply('b', output: 7),
    ]);
    expect(t.replies, 2);
    expect(t.buckets.single.tokens.output, 17);
    expect({for (final u in t.tools) u.tool: u.count}, {'Bash': 1, 'Read': 1});
  });

  test('passes over broken lines, other types and synthetic replies', () {
    final t = parse([
      '{"type":"assistant","usage"',
      '{"type":"user","message":{"content":"\\"assistant\\" \\"usage\\""}}',
      '{"type":"assistant","message":{"usage":"?"}}',
      reply('a', model: '<synthetic>'),
      reply('b'),
    ]);
    expect(t.replies, 1);
  });

  test('puts a reply on its local day', () {
    final t = parse([
      reply('a', at: DateTime(2026, 12, 9, 23, 59)),
      reply('b', at: DateTime(2026, 12, 10, 0, 0)),
    ]);
    expect(t.buckets.map((b) => b.day), ['2026-12-09', '2026-12-10']);
  });

  test('keeps pull requests but no conversation text', () {
    final t = parse([
      reply('a'),
      '{"type":"pr-link","prNumber":12,"prRepository":"o/r"}',
      '{"type":"user","message":{"content":"a secret"}}',
    ]);
    expect(t.pullRequests, ['o/r#12']);
    expect(jsonEncode(t.toJson()), isNot(contains('secret')));
  });

  test('counts subagents in their session', () {
    final ledger = Ledger([
      parse([reply('a')], key: 's1.jsonl'),
      parse([reply('b')], key: 's1/subagents/agent-x.jsonl'),
      parse([reply('c')], key: 's2.jsonl'),
    ]);
    final s = {for (final s in ledger.sessions()) s.id: s.tokens.replies};
    expect(s, {'s1': 2, 's2': 1});
  });

  test('filters by day', () {
    final ledger = Ledger([
      parse([
        reply('a', at: DateTime(2026, 12, 1)),
        reply('b', at: DateTime(2026, 12, 10)),
      ]),
    ]);
    expect(
      ledger.totals((b) => b.model, from: '2026-12-04').values.single.replies,
      1,
    );
    expect(ledger.firstDay, '2026-12-01');
  });

  test('a file that shrank keeps its older count', () {
    final ledger =
        Ledger([
          parse([reply('a'), reply('b')]),
        ])..merge([
          parse([reply('a')], stamp: const Stamp(0, 2)),
        ]);
    expect(ledger.transcripts.single.replies, 2);
    expect(ledger.stamps['s1.jsonl'], const Stamp(0, 2));
  });

  test('saves and loads the ledger', () {
    final file = LedgerFile('${tmp.path}/deep/history.json');
    expect(file.load().transcripts, isEmpty);
    file.save(
      Ledger([
        parse([
          reply('a', tools: ['Bash']),
        ]),
      ]),
    );
    final t = file.load().transcripts.single;
    expect(t.buckets.single.tokens.cacheRead, 5);
    expect(t.tools.single.tool, 'Bash');
    expect(t.stamp, const Stamp(1, 1));
  });

  test('refuses a ledger it does not understand', () {
    final path = '${tmp.path}/history.json';
    for (final text in ['{', '{"version":2}', '[]', '{"version":1}']) {
      File(path).writeAsStringSync(text);
      expect(LedgerFile(path).load, throwsFormatException, reason: text);
    }
  });

  test('scans only what changed, and keeps deleted files', () async {
    final log = File('${tmp.path}/proj/s1.jsonl')
      ..createSync(recursive: true)
      ..writeAsStringSync('${reply('a')}\n');
    final ledger = Ledger((await scanNow(tmp.path, {})).changed);
    expect(ledger.transcripts.single.replies, 1);
    expect((await scanNow(tmp.path, ledger.stamps)).changed, isEmpty);

    log.writeAsStringSync('${reply('b')}\n', mode: FileMode.append);
    ledger.merge((await scanNow(tmp.path, ledger.stamps)).changed);
    expect(ledger.transcripts.single.replies, 2);

    log.deleteSync();
    ledger.merge((await scanNow(tmp.path, ledger.stamps)).changed);
    expect(ledger.transcripts.single.replies, 2);
  });

  test('finds the repository of a folder and of a worktree', () {
    final repo = '${tmp.path}/repo';
    Directory('$repo/.git').createSync(recursive: true);
    Directory('$repo/lib/deep').createSync(recursive: true);
    File('${tmp.path}/tree/.git')
      ..createSync(recursive: true)
      ..writeAsStringSync('gitdir: $repo/.git/worktrees/tree\n');
    final finder = ProjectFinder(home: tmp.path);
    expect(finder.find('$repo/lib/deep'), repo);
    expect(finder.find('$repo/gone/away'), repo);
    expect(finder.find('${tmp.path}/tree'), repo);
    expect(finder.find('${tmp.path}/plain'), '${tmp.path}/plain');
  });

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

  test('model names', () {
    expect(modelName('claude-opus-5-5'), 'Opus 5.5');
    expect(modelName('claude-sonnet-4-20250514'), 'Sonnet 4');
    expect(modelName('mystery'), 'mystery');
    expect(familyOf('claude-haiku-5-5'), ModelFamily.haiku);
    for (final id in [
      'us.anthropic.claude-opus-5-5-v1:0',
      'claude-opus-5-5@20261101',
      'claude-opus-5-5[1m]',
      'arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-opus-5-5',
    ]) {
      expect(modelName(id), 'Opus 5.5', reason: id);
      expect(familyOf(id), ModelFamily.opus, reason: id);
    }
    expect(modelName('claude-3-7-sonnet-20250219'), 'Sonnet 3.7');
    expect(
      familyOf('anthropic.claude-3-7-sonnet-20250219-v1:0'),
      ModelFamily.sonnet,
    );
  });
}
