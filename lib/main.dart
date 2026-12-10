import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'usage/meter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final home = Platform.environment['HOME'] ?? '';
  final meter = Meter(Places.ofHome(home))..start();
  runApp(ChashakuApp(meter: meter, home: home));
}
