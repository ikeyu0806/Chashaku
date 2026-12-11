import 'dart:convert';
import 'dart:io';

import 'package:chashaku/features/ledger/ledger.dart';
import 'package:chashaku/features/ledger/models.dart';
import 'package:chashaku/features/ledger/scanner.dart';
import 'package:chashaku/features/ledger/transcript.dart';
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
