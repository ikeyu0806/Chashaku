import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// Every transcript ever counted. Claude Code deletes its logs after a while,
/// so the ledger keeps the numbers of files that are already gone.
class Ledger {
  Ledger([Iterable<Transcript> transcripts = const []]) {
    merge(transcripts);
  }

  final Map<String, Transcript> _byKey = {};

  Iterable<Transcript> get transcripts => _byKey.values;

  Map<String, Stamp> get stamps => {
    for (final t in _byKey.values) t.key: t.stamp,
  };

  /// Takes in newer readings. A file that shrank keeps its older, larger count.
  void merge(Iterable<Transcript> readings) {
    for (final t in readings) {
      final old = _byKey[t.key];
      _byKey[t.key] = old != null && old.replies > t.replies
          ? old.withStamp(t.stamp)
          : t;
    }
  }

  String? get firstDay {
    String? first;
    for (final t in transcripts) {
      for (final b in t.buckets) {
        if (first == null || b.day.compareTo(first) < 0) first = b.day;
      }
    }
    return first;
  }

  /// Totals since [from] (a day, inclusive; null for everything), grouped by
  /// [groupOf].
  Map<String, Tokens> totals(
    String Function(Bucket b) groupOf, {
    String? from,
  }) {
    final out = <String, Tokens>{};
    for (final t in transcripts) {
      for (final b in t.buckets) {
        if (from != null && b.day.compareTo(from) < 0) continue;
        out.putIfAbsent(groupOf(b), Tokens.new).add(b.tokens);
      }
    }
    return out;
  }

  Tokens onDay(String day) {
    final sum = Tokens();
    for (final t in transcripts) {
      for (final b in t.buckets) {
        if (b.day == day) sum.add(b.tokens);
      }
    }
    return sum;
  }

  /// Output tokens by day, then by model family.
  Map<String, Map<ModelFamily, int>> outputByDay() {
    final out = <String, Map<ModelFamily, int>>{};
    for (final t in transcripts) {
      for (final b in t.buckets) {
        out
            .putIfAbsent(b.day, () => {})
            .update(
              familyOf(b.model),
              (n) => n + b.tokens.output,
              ifAbsent: () => b.tokens.output,
            );
      }
    }
    return out;
  }

  Map<String, int> toolCounts({String? from}) {
    final out = <String, int>{};
    for (final t in transcripts) {
      for (final u in t.tools) {
        if (from != null && u.day.compareTo(from) < 0) continue;
        out.update(u.tool, (n) => n + u.count, ifAbsent: () => u.count);
      }
    }
    return out;
  }

  /// Sessions with replies since [from], latest first. Subagents are counted
  /// in the session that started them.
  List<Session> sessions({String? from}) {
    final out = <String, Session>{};
    for (final t in transcripts) {
      for (final b in t.buckets) {
        if (from != null && b.day.compareTo(from) < 0) continue;
        out.putIfAbsent(t.session, () => Session(t.session))._take(t, b);
      }
    }
    for (final t in transcripts) {
      out[t.session]?.pullRequests.addAll(t.pullRequests);
    }
    return out.values.toList()..sort((a, b) => b.last.compareTo(a.last));
  }
}

class Session {
  Session(this.id);

  final String id;
  final Tokens tokens = Tokens();
  final Map<String, int> _projects = {};
  final Set<String> pullRequests = {};
  int first = 0;
  int last = 0;

  /// The project that got the most replies.
  String get project =>
      _projects.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  void _take(Transcript t, Bucket b) {
    tokens.add(b.tokens);
    _projects.update(
      b.project,
      (n) => n + b.tokens.replies,
      ifAbsent: () => b.tokens.replies,
    );
    if (first == 0 || t.first < first) first = t.first;
    if (t.last > last) last = t.last;
  }
}

/// Keeps a [Ledger] in one JSON file.
class LedgerFile {
  LedgerFile(this.path);

  static const version = 1;

  final String path;

  /// Throws a [FormatException] when the file is not one this version can read.
  Ledger load() {
    final file = File(path);
    if (!file.existsSync()) return Ledger();
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      if (j['version'] != version) {
        throw FormatException('version ${j['version']}');
      }
      return Ledger([
        for (final t in j['transcripts'] as List<Object?>)
          Transcript.fromJson(t as Map<String, Object?>),
      ]);
    } on TypeError catch (e) {
      throw FormatException('$e');
    } on RangeError catch (e) {
      throw FormatException('$e');
    }
  }

  /// Writes beside the file and swaps it in, so a crash never leaves half.
  void save(Ledger ledger) {
    File(path).parent.createSync(recursive: true);
    File('$path.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'version': version,
          'transcripts': [for (final t in ledger.transcripts) t.toJson()],
        }),
        flush: true,
      )
      ..renameSync(path);
  }
}
