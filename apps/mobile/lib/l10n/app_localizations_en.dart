// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class L10nEn extends L10n {
  L10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Evolion Editor';

  @override
  String get newProject => 'New project';

  @override
  String get aiStudio => 'AI Studio';

  @override
  String get soon => 'Soon';

  @override
  String get aiStudioSoon =>
      'AI Studio arrives after the core editor and Motion';

  @override
  String get tileImport => 'Import';

  @override
  String get tilePresets => 'Presets';

  @override
  String get tileFonts => 'Fonts';

  @override
  String get projects => 'Projects';

  @override
  String get noProjectsTitle => 'Create your first project';

  @override
  String get noProjectsBody =>
      'Projects live on this device and save automatically.';

  @override
  String get createProject => 'Create project';

  @override
  String get settings => 'Settings';

  @override
  String get aspectRatio => 'Aspect ratio';

  @override
  String get resolution => 'Resolution';

  @override
  String get frameRate => 'Frame rate';

  @override
  String get projectName => 'Project name';

  @override
  String projectDefaultName(int n) {
    return 'Project $n';
  }

  @override
  String get create => 'Create';

  @override
  String get cancel => 'Cancel';

  @override
  String get back => 'Back';

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get help => 'Help';

  @override
  String get export => 'Export';

  @override
  String undone(String label) {
    return 'Undone: $label';
  }

  @override
  String redone(String label) {
    return 'Redone: $label';
  }

  @override
  String get previewComingTitle => 'Preview';

  @override
  String get previewComingBody =>
      'Engine frames arrive in step 06 (GPU rendering).';

  @override
  String get layers => 'Layers';

  @override
  String get noLayers => 'No layers yet. Tap Add.';

  @override
  String get addText => 'Add text';

  @override
  String get tabEdit => 'Edit';

  @override
  String get tabMotion => 'Motion';

  @override
  String get tabEffects => 'Effects';

  @override
  String get tabAudio => 'Audio';

  @override
  String get tabColor => 'Color';

  @override
  String get tabAdd => 'Add';

  @override
  String get featureLater => 'Coming in a later step';

  @override
  String get demoMode =>
      'Demo mode: the engine didn\'t load, projects live in memory only';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get about => 'About';

  @override
  String get licenses => 'Licenses';

  @override
  String engineReal(int version) {
    return 'Engine: C++ (API v$version)';
  }

  @override
  String get engineFake => 'Engine: demo (in memory)';

  @override
  String textLayerName(int n) {
    return 'Text $n';
  }

  @override
  String get addTextLabel => 'add text';

  @override
  String get deleteLayerLabel => 'delete layer';

  @override
  String get delete => 'Delete';

  @override
  String durationMeta(String duration, String resolution, String fps) {
    return '$duration · $resolution · $fps fps';
  }
}
