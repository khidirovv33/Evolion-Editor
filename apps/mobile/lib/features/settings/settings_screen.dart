import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/engine_scope.dart';
import '../../l10n/app_localizations.dart';

/// App settings (SCREENS.md §2.9): language, about, licenses.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final settings = AppSettingsScope.of(context);
    final real = EngineScope.of(context).real;
    final current = settings.locale?.languageCode;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.settings, style: EvoType.heading),
        backgroundColor: EvoColors.background,
      ),
      body: ListView(
        padding: const EdgeInsets.all(EvoSpace.l),
        children: [
          Text(l.language, style: EvoType.caption),
          const SizedBox(height: EvoSpace.s),
          Wrap(
            spacing: EvoSpace.s,
            children: [
              EvoChip(
                label: l.languageSystem,
                selected: current == null,
                onTap: () => settings.locale = null,
              ),
              EvoChip(
                label: 'Русский',
                selected: current == 'ru',
                onTap: () => settings.locale = const Locale('ru'),
              ),
              EvoChip(
                label: 'English',
                selected: current == 'en',
                onTap: () => settings.locale = const Locale('en'),
              ),
            ],
          ),
          const SizedBox(height: EvoSpace.xxl),
          Text(l.about, style: EvoType.caption),
          const SizedBox(height: EvoSpace.s),
          EvoListRow(
            leading: const EvoLogo(size: 32, showWordmark: false),
            title: l.appTitle,
            subtitle: real ? l.engineReal(engineApiVersion) : l.engineFake,
          ),
          const SizedBox(height: EvoSpace.s),
          EvoListRow(
            title: l.licenses,
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                showLicensePage(context: context, applicationName: l.appTitle),
          ),
        ],
      ),
    );
  }
}
