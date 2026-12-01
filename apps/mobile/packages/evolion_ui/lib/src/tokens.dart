// Evolion design tokens. Source of truth for colours, type, spacing, radii and
// motion (docs/design/DESIGN_SYSTEM.md). Contrast ratios are enforced by
// test/contrast_test.dart.
import 'package:material_ui/material_ui.dart';

/// Colour tokens. Evolion is dark-only (BRAND.md).
abstract final class EvoColors {
  // Brand palette (BRAND.md).
  static const graphite = Color(0xFF101619);
  static const panel = Color(0xFF192226);
  static const teal = Color(0xFF55C7B5);
  static const brightTeal = Color(0xFF24DCC5);
  static const textPrimary = Color(0xFFF2F5F5);
  static const textSecondary = Color(0xFF929FA3);

  // Surfaces, from back to front.
  static const background = graphite;
  static const surface = panel;
  static const surfaceRaised = Color(0xFF212C31);
  static const surfaceOverlay = Color(0xFF26333A);
  static const scrim = Color(0x99000000);

  // Text.
  static const textTertiary = Color(
    0xFF849499,
  ); // hints; >= 4.5:1 on all surfaces
  static const textDisabled = Color(0xFF55636A); // disabled only (exempt)
  static const onAccent = graphite; // text/icons on teal fills (10.5:1)

  // Lines.
  static const borderSubtle = Color(0xFF2B373C); // decorative dividers
  static const borderStrong = Color(
    0xFF687A82,
  ); // input/interactive outlines (>= 3:1)

  // Accent roles.
  static const accent = teal;
  static const accentActive = brightTeal;
  static Color accentSoft = teal.withValues(alpha: 0.16);
  static Color focusRing = brightTeal.withValues(alpha: 0.6);

  // Status.
  static const danger = Color(0xFFEE7477);
  static const warning = Color(0xFFE8B45A);
  static const success = Color(0xFF4CC38A);
  static const violet = Color(0xFF9A8BFF);

  // Timeline layer kinds.
  static const layerVideo = Color(0xFF34505E);
  static const layerImage = Color(0xFF6E5A8A);
  static const layerText = Color(0xFF2F6F8C);
  static const layerShape = Color(0xFF2E8C7E);
  static const layerEffect = Color(0xFF7466D1);
  static const layerAudio = Color(0xFF1F6F66);
  static const layerAdjustment = Color(0xFF8A6A2E);
  static const layerGroup = Color(0xFF3F4E55);
  static const keyframe = Color(0xFFF2F5F5);
  static const keyframeActive = brightTeal;
  static const playhead = Color(0xFFFFFFFF);

  // Gradients used by sliders (Color panel, mockup screen 3).
  static const temperatureTrack = [
    Color(0xFF4DA3FF),
    Color(0xFFE0E0E0),
    Color(0xFFFFA94D),
  ];
  static const tintTrack = [
    Color(0xFF4CC38A),
    Color(0xFFE0E0E0),
    Color(0xFFD86BD3),
  ];

  /// Primary call-to-action gradient. Text on it must be [onAccent]:
  /// white text on teal is only 2:1.
  static const ctaGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF35C9B5), Color(0xFF24A898)],
  );
}

/// Spacing on a 4 pt grid.
abstract final class EvoSpace {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0; // screen side padding
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

abstract final class EvoRadius {
  static const xs = 6.0; // keyframe chips, small tags
  static const s = 10.0; // chips, inputs, buttons
  static const m = 14.0; // tiles
  static const l = 18.0; // cards, panels
  static const xl = 24.0; // sheets
  static const full = 999.0;
}

/// Touch targets (Material / Apple HIG minimum is 44–48 dp).
abstract final class EvoSize {
  static const minTouch = 44.0;
  static const buttonM = 44.0;
  static const buttonS = 36.0;
  static const iconM = 22.0;
  static const iconS = 18.0;
  static const bottomBar = 68.0;
  static const topBar = 52.0;
  static const timelineRow = 44.0;
}

abstract final class EvoMotion {
  static const fast = Duration(
    milliseconds: 120,
  ); // state changes (press, toggle)
  static const normal = Duration(milliseconds: 200); // panels, tabs
  static const slow = Duration(milliseconds: 320); // sheets, page transitions
  static const standard = Curves.easeOutCubic;
  static const emphasized = Curves.easeOutBack;
}

/// Type scale. Family: Inter (SIL OFL 1.1, bundled variable font, approved
/// 2026-11-29). Sizes are logical pixels and respect system text scaling.
abstract final class EvoType {
  /// Use with `package: EvoType.package` when building a TextStyle by hand.
  static const family = 'Inter';
  static const package = 'evolion_ui';

  static const _base = TextStyle(
    fontFamily: family,
    package: package,
    color: EvoColors.textPrimary,
    height: 1.3,
    letterSpacing: 0,
  );

  static final display = _base.copyWith(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );
  static final title = _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w600,
  );
  static final heading = _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  static final body = _base.copyWith(fontSize: 14, fontWeight: FontWeight.w400);
  static final bodyStrong = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );
  static final label = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );
  static final caption = _base.copyWith(
    fontSize: 12,
    color: EvoColors.textSecondary,
  );
  static final micro = _base.copyWith(
    fontSize: 11,
    color: EvoColors.textSecondary,
  );

  /// Timecodes and numeric values: tabular figures so digits do not jump.
  static final numeric = _base.copyWith(
    fontSize: 13,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  static final timecode = numeric.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
}
