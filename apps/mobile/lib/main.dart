import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'app/licenses.dart';
import 'app/log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  FlutterError.onError = (details) => Log.error(
    'flutter',
    details.exceptionAsString(),
    details.exception,
    details.stack,
  );
  registerLicenses();
  final choice = await loadEngine();
  runApp(EvolionApp(engine: choice.engine, realEngine: choice.real));
}
