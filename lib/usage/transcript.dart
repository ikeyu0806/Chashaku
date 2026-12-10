import 'dart:convert';

import 'models.dart';

/// Reads the lines of one Claude Code transcript and keeps only the numbers.
///
/// The format is not documented, so anything unexpected is passed over.
class TranscriptParser {
  TranscriptParser({required this.projectOf});

  /// Maps a working directory to its project.
  final String Function(String cwd) projectOf;

  final Map<(String, String, String), Tokens> _buckets = {};
  final Map<(String, String), int> _tools = {};
  final Set<String> _pullRequests = {};
  final Set<String> _messages = {};
  final Set<String> _toolIds = {};
  int? _first;
  int? _last;

  void add(String line) {
    // Most of a transcript is bulky text; decode only the lines that count.
    final reply = line.contains('"assistant"') && line.contains('"usage"');
    final pr = line.contains('"pr-link"');
    if (!reply && !pr) return;
    try {
      final j = jsonDecode(line);
      if (j is! Map<String, Object?>) return;
      switch (j['type']) {
        case 'assistant':
          _reply(j);
        case 'pr-link':
          final repo = j['prRepository'], number = j['prNumber'];
          if (repo is String && number is int) {
            _pullRequests.add('$repo#$number');
          }
      }
    } on FormatException {
      // A line still being written. The next scan reads it whole.
    }
  }

  void _reply(Map<String, Object?> j) {
    final message = j['message'], stamp = j['timestamp'], cwd = j['cwd'];
    if (message is! Map<String, Object?> || stamp is! String) return;
    final time = DateTime.tryParse(stamp);
    final usage = message['usage'], model = message['model'];
    if (time == null || usage is! Map<String, Object?>) return;
    if (model is! String || model == '<synthetic>') return;

    final ms = time.millisecondsSinceEpoch;
    if (_first == null || ms < _first!) _first = ms;
    if (_last == null || ms > _last!) _last = ms;
    final day = dayOf(time);

    final content = message['content'];
    if (content is List<Object?>) {
      for (final c in content) {
        if (c is! Map<String, Object?> || c['type'] != 'tool_use') continue;
        final id = c['id'], name = c['name'];
        if (name is! String || (id is String && !_toolIds.add(id))) continue;
        _tools.update((day, name), (n) => n + 1, ifAbsent: () => 1);
      }
    }

    // One reply spans several lines, each repeating the same usage.
    final id = message['id'];
    if (id is String && !_messages.add(id)) return;
    int count(String key) => switch (usage[key]) {
      final int n => n,
      _ => 0,
    };
    final project = cwd is String ? projectOf(cwd) : '';
    _buckets
        .putIfAbsent((day, project, model), Tokens.new)
        .add(
          Tokens(
            replies: 1,
            input: count('input_tokens'),
            output: count('output_tokens'),
            cacheRead: count('cache_read_input_tokens'),
            cacheWrite: count('cache_creation_input_tokens'),
          ),
        );
  }

  Transcript finish(String key, Stamp stamp) => Transcript(
    key: key,
    stamp: stamp,
    first: _first ?? 0,
    last: _last ?? 0,
    buckets: [
      for (final MapEntry(key: k, value: v) in _buckets.entries)
        Bucket(k.$1, k.$2, k.$3, v),
    ],
    tools: [
      for (final MapEntry(key: k, value: v) in _tools.entries)
        ToolUse(k.$1, k.$2, v),
    ],
    pullRequests: _pullRequests.toList(),
  );
}
