import 'package:engine_bridge/engine_bridge.dart';

/// "MM:SS" (or "H:MM:SS") for durations in ticks.
String formatDuration(int ticks) {
  final total = ticks ~/ ticksPerSecond;
  final h = total ~/ 3600, m = (total ~/ 60) % 60, s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// "HH:MM:SS:FF" timecode (ADR-0002); FF uses the nominal frame rate.
String formatTimecode(int ticks, FrameRate fps) {
  final frames = ticks ~/ fps.frameTicks;
  final nominal = (fps.num + fps.den ~/ 2) ~/ fps.den;
  final seconds = frames ~/ nominal;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(seconds ~/ 3600)}:${two((seconds ~/ 60) % 60)}:${two(seconds % 60)}:${two(frames % nominal)}';
}

/// "1080p", "4K" — by the short side.
String formatResolution(int width, int height) {
  final short = width < height ? width : height;
  return short >= 2160 ? '4K' : '${short}p';
}

/// "30", "29.97".
String formatFps(FrameRate fps) {
  final v = fps.fps;
  return v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);
}
