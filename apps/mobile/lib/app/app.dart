import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../l10n/app_localizations.dart';
import 'engine_scope.dart';

/// App-wide settings the user can change (language for now).
class AppSettings extends ChangeNotifier {
  Locale? _locale; // null = follow the system
  Locale? get locale => _locale;
  set locale(Locale? value) {
    _locale = value;
    notifyListeners();
  }
}

class EvolionApp extends StatefulWidget {
  const EvolionApp({
    super.key,
    required this.engine,
    required this.realEngine,
    this.settings,
  });

  final EvoEngine engine;
  final bool realEngine;
  final AppSettings? settings;

  @override
  State<EvolionApp> createState() => _EvolionAppState();
}

class _EvolionAppState extends State<EvolionApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();

  @override
  Widget build(BuildContext context) {
    return EngineScope(
      engine: widget.engine,
      real: widget.realEngine,
      child: ListenableBuilder(
        listenable: _settings,
        builder: (context, _) => AppSettingsScope(
          settings: _settings,
          child: MaterialApp(
            onGenerateTitle: (context) => L10n.of(context).appTitle,
            debugShowCheckedModeBanner: false,
            theme: EvoTheme.dark(),
            locale: _settings.locale,
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: const HomeScreen(),
          ),
        ),
      ),
    );
  }
}

class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSettingsScope>()!.notifier!;
}
