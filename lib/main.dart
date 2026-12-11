import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/meter.dart';
import 'features/limits/claude_cli.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final home = Platform.environment['HOME'] ?? '';
  final meter = Meter(Places.ofHome(home), cli: ClaudeCli(home: home))..start();
  runApp(ChashakuApp(meter: meter, home: home));
}
