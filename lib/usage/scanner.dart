import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'models.dart';
import 'transcript.dart';

class ScanResult {
  ScanResult(this.changed, this.unreadable);

  final List<Transcript> changed;

  /// How many files could not be read.
  final int unreadable;
}

/// Reads every transcript under [root] that differs from [known], off the UI
/// thread. Throws a [FileSystemException] when [root] cannot be listed.
Future<ScanResult> scanTranscripts(String root, Map<String, Stamp> known) =>
    Isolate.run(() => scanNow(root, known));

Future<ScanResult> scanNow(String root, Map<String, Stamp> known) async {
  final newest = <String, (File, Stamp)>{};
  var unreadable = 0;
  for (final folder in Directory(root).listSync(followLinks: false)) {
    if (folder is! Directory) continue;
    final List<FileSystemEntity> entries;
    try {
      entries = folder.listSync(recursive: true, followLinks: false);
    } on FileSystemException {
      unreadable++;
      continue;
    }
    for (final f in entries) {
      if (f is! File || !f.path.endsWith('.jsonl')) continue;
      final stat = f.statSync();
      if (stat.type == FileSystemEntityType.notFound) continue;
      final stamp = Stamp(stat.size, stat.modified.millisecondsSinceEpoch);
      final key = f.path.substring(folder.path.length + 1);
      // The same session can appear twice when its project folder moved.
      final other = newest[key];
      if (other == null || stamp.modified > other.$2.modified) {
        newest[key] = (f, stamp);
      }
    }
  }

  final projects = ProjectFinder(home: Platform.environment['HOME'] ?? '');
  final changed = <Transcript>[];
  for (final MapEntry(:key, value: (file, stamp)) in newest.entries) {
    if (known[key] == stamp) continue;
    try {
      final parser = TranscriptParser(projectOf: projects.find);
      await file
          .openRead()
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach(parser.add);
      changed.add(parser.finish(key, stamp));
    } on FileSystemException {
      unreadable++;
    }
  }
  return ScanResult(changed, unreadable);
}

/// Finds the project a folder belongs to: the nearest Git repository above it,
/// or the folder itself. A linked worktree counts as its main repository.
class ProjectFinder {
  ProjectFinder({required this.home});

  final String home;
  final Map<String, String> _found = {};

  String find(String cwd) => _found.putIfAbsent(cwd, () => _find(cwd));

  String _find(String cwd) {
    try {
      var dir = Directory(cwd);
      while (dir.path != home && dir.path != dir.parent.path) {
        final git = '${dir.path}/.git';
        switch (FileSystemEntity.typeSync(git)) {
          case FileSystemEntityType.directory:
            return dir.path;
          case FileSystemEntityType.file:
            final at = File(git).readAsStringSync();
            final m = RegExp(r'^gitdir: (.+)/\.git/worktrees/').firstMatch(at);
            return m?[1] ?? dir.path;
          default:
            dir = dir.parent;
        }
      }
    } on FileSystemException {
      // The folder is gone or closed to us.
    }
    return cwd;
  }
}
