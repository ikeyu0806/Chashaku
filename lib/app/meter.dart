import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../features/ledger/ledger.dart';
import '../features/ledger/scanner.dart';
import '../features/limits/claude_cli.dart';
import '../features/limits/limits.dart';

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
  Meter(
    this.places, {
    this.cli,
    this.interval = const Duration(minutes: 1),
    this.limitsInterval = const Duration(minutes: 5),
  });

  final Places places;
  final ClaudeCli? cli;
  final Duration interval;
  final Duration limitsInterval;

  Ledger ledger = Ledger();
  PlanLimits? limits;

  /// The month's spend against the user's own limit, while usage credits are
  /// on.
  SpendLimit? spend;
  Account? account;

  /// Nothing to show for limits: this account is billed by use.
  bool unlimited = false;
  DateTime? updatedAt;
  bool busy = false;

  /// What went wrong, in words for the screen.
  String? error;
  String? _ledgerError;
  bool _unsaved = false;
  bool _askingLimits = false;
  Timer? _limitsTimer;

  Timer? _timer;
  bool _disposed = false;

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
    refreshLimits();
    _limitsTimer ??= Timer.periodic(limitsInterval, (_) => refreshLimits());
  }

  /// Everything, at the user's request.
  Future<void> refreshAll() => Future.wait([refresh(), refreshLimits()]);

  Future<void> refreshLimits() async {
    if (_askingLimits) return;
    _askingLimits = true;
    try {
      final r = await cli?.read();
      if (r?.account != null) {
        account = r!.account;
        unlimited = r.unlimited;
        // Only from a full answer: a failed reading says nothing about it.
        if (r.limits != null) spend = r.spend;
      }
      // The Claude app's file stands in until the command answers.
      for (final found in [r?.limits, PlanLimits.readHistory(places.limits)]) {
        if (found == null || found.isEmpty) continue;
        if (limits == null || found.at.isAfter(limits!.at)) limits = found;
      }
    } catch (e) {
      debugPrint('limits: $e'); // The screen shows how old the last one is.
    } finally {
      _askingLimits = false;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    if (busy) return;
    busy = true;
    notifyListeners();
    String? problem;
    try {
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
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _limitsTimer?.cancel();
    super.dispose();
  }
}
