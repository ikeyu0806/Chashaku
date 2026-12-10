import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ledger.dart';
import 'limits.dart';
import 'scanner.dart';

/// Where Chashaku reads from and writes to.
class Places {
  const Places({
    required this.transcripts,
    required this.limits,
    required this.ledger,
  });

  final String transcripts;
  final String limits;
  final String ledger;

  factory Places.ofHome(String home) {
    final config = Platform.environment['CLAUDE_CONFIG_DIR'] ?? '$home/.claude';
    final support = '$home/Library/Application Support';
    return Places(
      transcripts: '$config/projects',
      limits: '$support/Claude/plan-usage-history.json',
      ledger: '$support/dev.ikeyu.chashaku/history.json',
    );
  }
}

/// Rescans the transcripts now and then and keeps the latest numbers.
class Meter extends ChangeNotifier {
  Meter(this.places, {this.interval = const Duration(minutes: 1)});

  final Places places;
  final Duration interval;

  Ledger ledger = Ledger();
  PlanLimits? limits;
  DateTime? updatedAt;
  bool busy = false;

  /// What went wrong, in words for the screen.
  String? error;
  String? _ledgerError;
  bool _unsaved = false;

  Timer? _timer;

  void start() {
    try {
      ledger = LedgerFile(places.ledger).load();
    } on FileSystemException catch (e) {
      _ledgerError = '履歴を読めませんでした：${e.message}';
    } on FormatException {
      // Never write over a history we could not read.
      _ledgerError = '履歴を読めませんでした。${places.ledger} を確認してください';
    }
    refresh();
    _timer ??= Timer.periodic(interval, (_) => refresh());
  }

  Future<void> refresh() async {
    if (busy) return;
    busy = true;
    notifyListeners();
    String? problem;
    try {
      limits = PlanLimits.read(places.limits);
      final r = await scanTranscripts(places.transcripts, ledger.stamps);
      if (r.unreadable > 0) problem = '読めないログが ${r.unreadable} 件あります';
      if (r.changed.isNotEmpty) {
        ledger.merge(r.changed);
        _unsaved = true;
      }
      if (_unsaved && _ledgerError == null) {
        LedgerFile(places.ledger).save(ledger);
        _unsaved = false;
      }
      updatedAt = DateTime.now();
    } on FileSystemException catch (e) {
      problem = e.path == places.transcripts
          ? 'Claude Code のログが見つかりません'
          : '履歴を保存できませんでした：${e.message}';
    } catch (e) {
      problem = '集計できませんでした：$e';
    } finally {
      busy = false;
    }
    error = _ledgerError ?? problem;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
