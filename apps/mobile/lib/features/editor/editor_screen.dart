import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/engine_scope.dart';
import '../../app/format.dart';
import '../../l10n/app_localizations.dart';
import 'editor_controller.dart';
import 'panels.dart';
import 'preview_view.dart';
import 'timeline_view.dart';

/// Editor (SCREENS.md §2.5): wireframe preview, transport, timeline, panels
/// and layer tools. Every change is an engine operation (PROJECT_MODEL §9).
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.project});
  final EvoProject project;

  @override
  State<EditorScreen> createState() => EditorScreenState();
}

class EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  EditorController? _c;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  /// The editor state (exposed for widget tests).
  EditorController get controller => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= EditorController(
      project: widget.project,
      events: EngineScope.of(context).engine.events,
      onMessage: _toast,
    )..addListener(_onChange);
    _c!.l10n = L10n.of(context);
  }

  void _onChange() {
    if (!mounted) return;
    final playing = controller.playing;
    if (playing && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!playing && _ticker.isActive) {
      _ticker.stop();
    }
    setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = elapsed - _last;
    _last = elapsed;
    controller.advance(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _c?.removeListener(_onChange);
    _c?.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(milliseconds: 1400),
        ),
      );
  }

  void _undo() {
    final label = controller.undo();
    if (label.isNotEmpty) _toast(L10n.of(context).undone(label));
  }

  void _redo() {
    final label = controller.redo();
    if (label.isNotEmpty) _toast(L10n.of(context).redone(label));
  }

  Future<void> _rename() async {
    final r = controller.selected;
    if (r == null) return;
    final l = L10n.of(context);
    final text = TextEditingController(text: r.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: EvoColors.surfaceRaised,
        title: Text(l.renameTitle, style: EvoType.title),
        content: EvoTextField(controller: text, autofocus: true),
        actions: [
          EvoButton(
            label: l.cancel,
            variant: EvoButtonVariant.ghost,
            size: EvoButtonSize.small,
            onPressed: () => Navigator.pop(context),
          ),
          EvoButton(
            label: l.done,
            size: EvoButtonSize.small,
            onPressed: () => Navigator.pop(context, text.text),
          ),
        ],
      ),
    );
    text.dispose();
    if (name != null) controller.rename(r.id, name);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l = L10n.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _topBar(c, l),
            Expanded(
              flex: 40,
              child: Container(
                color: Colors.black,
                padding: const EdgeInsets.all(EvoSpace.s),
                child: PreviewView(
                  key: const ValueKey('preview'),
                  controller: c,
                ),
              ),
            ),
            _transport(c, l),
            Expanded(
              flex: 40,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Column(
                      children: [
                        _timelineBar(c, l),
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: TimelineView(
                                  key: const ValueKey('timeline'),
                                  controller: c,
                                ),
                              ),
                              if (c.rows.isEmpty)
                                Positioned(
                                  left: TimelineGeometry.headerW,
                                  right: 0,
                                  top: TimelineGeometry.rulerH,
                                  height: TimelineGeometry.rowH * 2,
                                  child: IgnorePointer(
                                    child: Center(
                                      child: Text(
                                        l.noLayers,
                                        style: EvoType.caption,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (c.panel != EditorPanel.none)
                    Positioned.fill(child: EditorPanelHost(controller: c)),
                ],
              ),
            ),
            _bottomBar(c, l),
          ],
        ),
      ),
    );
  }

  Widget _topBar(EditorController c, L10n l) {
    final p = widget.project;
    final idle = !c.gestureActive;
    return SizedBox(
      height: EvoSize.topBar,
      child: Row(
        children: [
          EvoIconButton(
            icon: Icons.arrow_back_ios_new,
            size: 20,
            tooltip: l.back,
            onPressed: () => Navigator.pop(context),
          ),
          EvoIconButton(
            icon: Icons.undo,
            tooltip: l.undo,
            onPressed: idle && p.canUndo ? _undo : null,
          ),
          EvoIconButton(
            icon: Icons.redo,
            tooltip: l.redo,
            onPressed: idle && p.canRedo ? _redo : null,
          ),
          Expanded(
            child: Text(
              c.doc['meta']['name'] as String,
              style: EvoType.heading,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: EvoSpace.s),
            child: EvoButton(
              label: l.export,
              icon: Icons.ios_share,
              size: EvoButtonSize.small,
              onPressed: () => _toast(l.featureLater),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transport(EditorController c, L10n l) {
    final fps = c.frameRate;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: EvoSpace.m),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${formatTimecode(c.playhead, fps)} / ${formatTimecode(c.duration, fps)}',
              style: EvoType.timecode.copyWith(fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
            ),
          ),
          EvoIconButton(
            icon: Icons.skip_previous,
            tooltip: l.toStart,
            onPressed: () => c.seek(0),
          ),
          EvoIconButton(
            icon: Icons.chevron_left,
            tooltip: l.prevFrame,
            onPressed: () => c.stepFrames(-1),
          ),
          EvoIconButton(
            icon: c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            tooltip: c.playing ? l.pause : l.play,
            onPressed: () => c.setPlaying(!c.playing),
          ),
          EvoIconButton(
            icon: Icons.chevron_right,
            tooltip: l.nextFrame,
            onPressed: () => c.stepFrames(1),
          ),
          EvoIconButton(
            icon: Icons.skip_next,
            tooltip: l.toEnd,
            onPressed: () => c.seek(c.duration),
          ),
        ],
      ),
    );
  }

  Widget _timelineBar(EditorController c, L10n l) {
    final sel = c.selected;
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: EvoColors.surface,
        border: Border(
          top: BorderSide(color: EvoColors.borderSubtle),
          bottom: BorderSide(color: EvoColors.borderSubtle),
        ),
      ),
      child: Row(
        children: [
          EvoIconButton(
            icon: Icons.u_turn_left,
            size: 20,
            active: c.snapping,
            tooltip: c.snapping ? l.snapOn : l.snapOff,
            onPressed: c.toggleSnapping,
          ),
          if (sel != null) ...[
            EvoIconButton(
              icon: Icons.keyboard_arrow_left,
              size: 20,
              tooltip: l.prevKey,
              onPressed: () => c.jumpKey(-1),
            ),
            EvoIconButton(
              icon: Icons.diamond_outlined,
              size: 18,
              tooltip: l.panelAnimation,
              onPressed: () => c.openPanel(EditorPanel.animation),
            ),
            EvoIconButton(
              icon: Icons.keyboard_arrow_right,
              size: 20,
              tooltip: l.nextKey,
              onPressed: () => c.jumpKey(1),
            ),
          ],
          const Spacer(),
          EvoIconButton(
            icon: Icons.remove,
            size: 20,
            tooltip: l.zoomOut,
            onPressed: () => c.zoom(1 / 1.5),
          ),
          EvoIconButton(
            icon: Icons.add,
            size: 20,
            tooltip: l.zoomIn,
            onPressed: () => c.zoom(1.5),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(EditorController c, L10n l) {
    final sel = c.selected;
    if (sel == null) {
      return EvoBottomTabs(
        items: [
          EvoTabItem(icon: Icons.add_box_outlined, label: l.tabAdd),
          EvoTabItem(icon: Icons.content_cut, label: l.tabEdit),
          EvoTabItem(icon: Icons.gesture, label: l.tabMotion),
          EvoTabItem(icon: Icons.auto_awesome_outlined, label: l.tabEffects),
          EvoTabItem(icon: Icons.music_note_outlined, label: l.tabAudio),
          EvoTabItem(
            icon: Icons.palette_outlined,
            label: l.tabColor,
            badge: 'P2',
          ),
        ],
        selected: c.panel == EditorPanel.add ? 0 : null,
        onSelected: (i) {
          if (i == 0) {
            c.openPanel(
              c.panel == EditorPanel.add ? EditorPanel.none : EditorPanel.add,
            );
          } else {
            _toast(l.featureLater);
          }
        },
      );
    }
    final tools = <(EvoTabItem, VoidCallback, EditorPanel?)>[
      (
        EvoTabItem(icon: Icons.open_with, label: l.panelProperties),
        () => c.openPanel(EditorPanel.properties),
        EditorPanel.properties,
      ),
      (
        EvoTabItem(icon: Icons.diamond_outlined, label: l.panelAnimation),
        () => c.openPanel(EditorPanel.animation),
        EditorPanel.animation,
      ),
      (
        EvoTabItem(icon: Icons.content_cut, label: l.toolSplit),
        c.splitSelected,
        null,
      ),
      (
        EvoTabItem(icon: Icons.copy_all_outlined, label: l.toolDuplicate),
        c.duplicateSelected,
        null,
      ),
      (
        EvoTabItem(icon: Icons.edit_outlined, label: l.toolRename),
        _rename,
        null,
      ),
      (
        EvoTabItem(icon: Icons.delete_outline, label: l.delete),
        c.deleteSelected,
        null,
      ),
    ];
    var active = tools.indexWhere((t) => t.$3 == c.panel);
    if (c.panel == EditorPanel.curve) active = 1;
    return Row(
      children: [
        Container(
          height: EvoSize.bottomBar,
          decoration: const BoxDecoration(
            color: EvoColors.background,
            border: Border(top: BorderSide(color: EvoColors.borderSubtle)),
          ),
          child: EvoIconButton(
            icon: Icons.close,
            tooltip: l.deselect,
            onPressed: () => c.select(null),
          ),
        ),
        Expanded(
          child: EvoBottomTabs(
            items: [for (final t in tools) t.$1],
            selected: active < 0 ? null : active,
            onSelected: (i) => tools[i].$2(),
          ),
        ),
      ],
    );
  }
}
