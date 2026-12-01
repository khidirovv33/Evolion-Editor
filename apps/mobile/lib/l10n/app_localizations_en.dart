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

  @override
  String get addTextTile => 'Text';

  @override
  String get addRect => 'Rectangle';

  @override
  String get addEllipse => 'Ellipse';

  @override
  String get addStar => 'Star';

  @override
  String get addSolid => 'Solid';

  @override
  String get addLayerRow => 'Layer';

  @override
  String shapeLayerName(int n) {
    return 'Shape $n';
  }

  @override
  String solidLayerName(int n) {
    return 'Solid $n';
  }

  @override
  String get addShapeLabel => 'add shape';

  @override
  String get addSolidLabel => 'add solid';

  @override
  String get duplicateLayerLabel => 'duplicate layer';

  @override
  String get splitLayerLabel => 'split layer';

  @override
  String get renameLayerLabel => 'rename layer';

  @override
  String get visibilityLabel => 'layer visibility';

  @override
  String get lockLabel => 'layer lock';

  @override
  String get moveLayerLabel => 'move layer';

  @override
  String get trimLayerLabel => 'trim layer';

  @override
  String get transformLabel => 'transform';

  @override
  String changePropertyLabel(String name) {
    return 'change “$name”';
  }

  @override
  String get addKeyLabel => 'add keyframe';

  @override
  String get removeKeyLabel => 'remove keyframe';

  @override
  String get interpLabel => 'interpolation';

  @override
  String get curveLabel => 'curve';

  @override
  String get panelAdd => 'Add layer';

  @override
  String get panelProperties => 'Properties';

  @override
  String get panelAnimation => 'Animation';

  @override
  String get panelCurve => 'Curve';

  @override
  String get propPosition => 'Position';

  @override
  String get propPositionX => 'Position X';

  @override
  String get propPositionY => 'Position Y';

  @override
  String get propScale => 'Scale';

  @override
  String get propRotation => 'Rotation';

  @override
  String get propOpacity => 'Opacity';

  @override
  String get propAnchor => 'Anchor point';

  @override
  String get propTextSize => 'Text size';

  @override
  String get propColor => 'Colour';

  @override
  String get interpHold => 'Hold';

  @override
  String get interpLinear => 'Linear';

  @override
  String get interpEaseIn => 'Ease in';

  @override
  String get interpEaseOut => 'Ease out';

  @override
  String get interpEaseInOut => 'Ease in-out';

  @override
  String get interpCurve => 'Curve';

  @override
  String get presetBack => 'Back';

  @override
  String get presetOvershoot => 'Overshoot';

  @override
  String get noAnimatedProps =>
      'No animated properties. Tap ◆ next to a property in Properties.';

  @override
  String get curveNeedsTwoKeys => 'A curve needs two keyframes.';

  @override
  String get prevKey => 'Previous keyframe';

  @override
  String get nextKey => 'Next keyframe';

  @override
  String keyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count keyframes',
      one: '$count keyframe',
      zero: 'No keyframes',
    );
    return '$_temp0';
  }

  @override
  String get toStart => 'To start';

  @override
  String get prevFrame => 'Previous frame';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get nextFrame => 'Next frame';

  @override
  String get toEnd => 'To end';

  @override
  String get snapOn => 'Snapping on';

  @override
  String get snapOff => 'Snapping off';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String get toolSplit => 'Split';

  @override
  String get toolDuplicate => 'Duplicate';

  @override
  String get toolRename => 'Rename';

  @override
  String get deselect => 'Deselect';

  @override
  String get renameTitle => 'Rename layer';

  @override
  String get done => 'Done';

  @override
  String get layerLocked => 'The layer is locked';

  @override
  String get splitOutside => 'The playhead is outside the layer';
}
