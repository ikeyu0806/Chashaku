import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'limits.dart';

/// How Claude Code is paid for.
class Account {
  const Account({required this.subscription, this.plan});

  /// Signed in to a claude.ai plan, rather than billed through an API or a
  /// cloud provider.
  final bool subscription;

  /// `pro`, `max`, `team`, `enterprise`.
  final String? plan;

  String get label => switch (plan) {
    _ when !subscription => 'API',
    final String p when p.isNotEmpty => p[0].toUpperCase() + p.substring(1),
    _ => '',
  };

  /// Reads `claude auth status`. Keeps neither the name nor the address in it.
  static Account? parse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map<String, Object?> || j['loggedIn'] != true) return null;
      final plan = j['subscriptionType'];
      return Account(
        subscription:
            j['authMethod'] == 'claude.ai' && j['apiProvider'] == 'firstParty',
        plan: plan is String ? plan : null,
      );
    } on FormatException {
      return null;
    }
  }
}

class UsageReading {
  const UsageReading(this.account, this.limits, [this.spend]);

  final Account? account;

  /// Null when they could not be read.
  final PlanLimits? limits;

  /// Null when it could not be read, or while usage credits are off.
  final SpendLimit? spend;

  /// Whether the account has no percentage limits to show at all: billed by
  /// use, through an API, a cloud provider or a usage-based plan.
  bool get unlimited {
    final a = account;
    if (a == null) return false;
    if (!a.subscription) return true;
    return a.plan == 'enterprise' && (limits?.isEmpty ?? false);
  }
}

/// Asks the `claude` command about the account. `/usage` is answered without
/// the model, so it costs nothing.
class ClaudeCli {
  ClaudeCli({
    required this.home,
    this.run = runProgram,
    Future<String?> Function()? find,
  }) {
    _find = find ?? _search;
  }

  final String home;

  /// Runs a program and returns its output, or null when it fails.
  final Future<String?> Function(String program, List<String> arguments) run;
  late final Future<String?> Function() _find;

  String? _path;
  bool _refused = false;

  Future<UsageReading?> read() async {
    final claude = _path ??= await _find();
    if (claude == null) return null;
    final status = await run(claude, ['auth', 'status']);
    final account = status == null ? null : Account.parse(status);
    if (account == null) _path = null; // Perhaps it moved; look again.
    if (account == null || !account.subscription || _refused) {
      return UsageReading(account, null);
    }
    // A stream, for the data that comes with the text of `/usage`.
    final out = await run(claude, const [
      '-p', '/usage', '--output-format', 'stream-json', '--verbose', //
      '--model', 'haiku', '--no-session-persistence', '--safe-mode',
      '--strict-mcp-config',
    ]);
    if (out == null) return UsageReading(account, null);
    final now = DateTime.now();
    Map<String, Object?>? result;
    Object? report;
    for (final line in const LineSplitter().convert(out)) {
      final Object? j;
      try {
        j = jsonDecode(line);
      } on FormatException {
        continue;
      }
      if (j is! Map<String, Object?>) continue;
      if (j['type'] == 'result') result = j;
      if (j['usage_report'] case final Map<String, Object?> r) report = r;
    }
    if (result == null) return UsageReading(account, null);
    if (result['num_turns'] != 0) {
      // This version passed `/usage` on to the model. Never do that again.
      _refused = true;
      return UsageReading(account, null);
    }
    final text = result['result'];
    if (result['is_error'] == true || text is! String) {
      return UsageReading(account, null);
    }
    final extra = switch (report) {
      {'rate_limits': {'extra_usage': final Object? e}} => e,
      _ => null,
    };
    return UsageReading(
      account,
      PlanLimits.parseUsage(text, now),
      SpendLimit.parse(extra, now),
    );
  }

  /// Apps opened from the Dock do not get the PATH of a terminal.
  Future<String?> _search() async {
    for (final path in [
      '$home/.local/bin/claude',
      '/opt/homebrew/bin/claude',
      '/usr/local/bin/claude',
      '$home/.claude/local/claude',
    ]) {
      if (File(path).existsSync()) return path;
    }
    final out = await run('/bin/zsh', ['-lc', 'command -v claude']);
    final path = out?.trim().split('\n').last;
    return path != null && path.startsWith('/') ? path : null;
  }

  static Future<String?> runProgram(
    String program,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      // Away from any project, so no project's settings apply.
      final process = await Process.start(
        program,
        arguments,
        workingDirectory: '/',
      );
      final killer = Timer(timeout, () => process.kill(ProcessSignal.sigkill));
      try {
        unawaited(process.stdin.close().catchError((_) {}));
        final errors = process.stderr.drain<void>();
        final out = await process.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .join();
        await errors;
        return await process.exitCode == 0 ? out : null;
      } finally {
        killer.cancel();
      }
    } on ProcessException {
      return null;
    }
  }
}
