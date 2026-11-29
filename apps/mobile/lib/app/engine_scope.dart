import 'package:engine_bridge/engine_bridge.dart';
import 'package:material_ui/material_ui.dart';

/// Gives widgets access to the engine. `real` is false in demo mode
/// (FakeEngine), which the UI shows as a banner.
class EngineScope extends InheritedWidget {
  const EngineScope({
    super.key,
    required this.engine,
    required this.real,
    required super.child,
  });

  final EvoEngine engine;
  final bool real;

  static EngineScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<EngineScope>();
    assert(scope != null, 'EngineScope is missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(EngineScope oldWidget) =>
      engine != oldWidget.engine || real != oldWidget.real;
}
