import 'dart:async';
import 'dart:math';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/engine_scope.dart';
import '../../app/format.dart';
import '../../app/log.dart';
import '../../l10n/app_localizations.dart';

/// Editor shell (SCREENS.md §2.5). Step 05: real engine for project state,
/// transactions and undo/redo; preview, timeline drawing and tools arrive in
/// step 06 (the UX prototype in prototypes/ux_editor shows the target).
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.project});
  final EvoProject project;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late Map<String, dynamic> _doc = widget.project.document();
  StreamSubscription<EngineEvent>? _sub;
  int _tab = 0;

  EvoProject get _project => widget.project;

  Map<String, dynamic> get _comp {
    final id = _doc['mainCompositionId'];
    return (_doc['compositions'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['id'] == id);
  }

  List<Map<String, dynamic>> get _layers =>
      (_comp['layers'] as List).cast<Map<String, dynamic>>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sub ??= EngineScope.of(context).engine.events
        .where((e) => e.type == EngineEventType.projectChanged)
        .listen((_) => _refresh());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _doc = _project.document());
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(milliseconds: 1400),
      ),
    );

  void _run(void Function() action) {
    try {
      action();
    } on EngineException catch (e) {
      Log.warning('editor', 'operation rejected: ${e.status.name}');
      _toast(e.message);
    }
  }

  String _newId() {
    const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    final r = Random.secure();
    final time = DateTime.now().millisecondsSinceEpoch;
    var t = time;
    final head = List.filled(10, '0');
    for (var i = 9; i >= 0; i--) {
      head[i] = alphabet[t & 31];
      t >>= 5;
    }
    return head.join() +
        List.generate(16, (_) => alphabet[r.nextInt(32)]).join();
  }

  void _addText() {
    final l = L10n.of(context);
    final n = _layers.where((x) => x['kind'] == 'text').length + 1;
    final w = _comp['width'] as int, h = _comp['height'] as int;
    _run(
      () => _project.apply(
        Tx(l.addTextLabel, [
          {
            'op': 'layer.add',
            'compositionId': _comp['id'],
            'index': 0,
            'layer': {
              'id': _newId(),
              'kind': 'text',
              'name': l.textLayerName(n),
              'visible': true,
              'locked': false,
              'time': {'offset': 0, 'in': 0, 'out': 3 * ticksPerSecond},
              'transform': {
                'anchor': {
                  'value': [0, 0],
                },
                'position': {
                  'value': [w / 2, h / 2],
                },
                'scale': {
                  'value': [1, 1],
                },
                'rotation': {'value': 0},
                'opacity': {'value': 1},
              },
              'text': {
                'content': {'value': 'EVOLION'},
                'font': {'family': 'Inter', 'weight': 700, 'italic': false},
                'size': {'value': 140 * w / 1080},
                'color': {
                  'value': [0.949, 0.961, 0.961, 1],
                },
                'align': 'center',
              },
            },
          },
        ]),
      ),
    );
  }

  void _deleteLayer(String id) => _run(
    () => _project.apply(
      Tx(L10n.of(context).deleteLayerLabel, [
        {'op': 'layer.remove', 'layerId': id},
      ]),
    ),
  );

  void _undo() => _run(() => _toast(L10n.of(context).undone(_project.undo())));
  void _redo() => _run(() => _toast(L10n.of(context).redone(_project.redo())));

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final fps = FrameRate.fromJson(_comp['frameRate'] as Map<String, dynamic>);
    final w = _comp['width'] as int, h = _comp['height'] as int;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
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
                    onPressed: _project.canUndo ? _undo : null,
                  ),
                  EvoIconButton(
                    icon: Icons.redo,
                    tooltip: l.redo,
                    onPressed: _project.canRedo ? _redo : null,
                  ),
                  Expanded(
                    child: Text(
                      _doc['meta']['name'] as String,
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
            ),
            Expanded(
              flex: 40,
              child: Container(
                color: Colors.black,
                padding: const EdgeInsets.all(EvoSpace.s),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: w / h,
                    child: Container(
                      color: EvoColors.graphite,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(EvoSpace.l),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const EvoLogo(size: 28, showWordmark: false),
                          const SizedBox(height: EvoSpace.s),
                          Text(l.previewComingTitle, style: EvoType.heading),
                          const SizedBox(height: EvoSpace.xs),
                          Text(
                            l.previewComingBody,
                            style: EvoType.caption,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: EvoSpace.l),
              alignment: Alignment.centerLeft,
              child: Text(
                '${formatTimecode(0, fps)}  /  ${formatTimecode(_comp['duration'] as int, fps)}',
                style: EvoType.timecode,
              ),
            ),
            const Divider(),
            Expanded(
              flex: 34,
              child: _layers.isEmpty
                  ? Center(child: Text(l.noLayers, style: EvoType.caption))
                  : ListView.builder(
                      itemCount: _layers.length,
                      itemBuilder: (context, i) {
                        final layer = _layers[i];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            _iconFor(layer['kind'] as String),
                            color: EvoColors.textSecondary,
                          ),
                          title: Text(
                            layer['name'] as String,
                            style: EvoType.label,
                          ),
                          trailing: EvoIconButton(
                            icon: Icons.delete_outline,
                            tooltip: l.delete,
                            onPressed: () =>
                                _deleteLayer(layer['id'] as String),
                          ),
                        );
                      },
                    ),
            ),
            EvoBottomTabs(
              items: [
                EvoTabItem(icon: Icons.add_box_outlined, label: l.tabAdd),
                EvoTabItem(icon: Icons.content_cut, label: l.tabEdit),
                EvoTabItem(icon: Icons.gesture, label: l.tabMotion),
                EvoTabItem(
                  icon: Icons.auto_awesome_outlined,
                  label: l.tabEffects,
                ),
                EvoTabItem(icon: Icons.music_note_outlined, label: l.tabAudio),
                EvoTabItem(
                  icon: Icons.palette_outlined,
                  label: l.tabColor,
                  badge: 'P2',
                ),
              ],
              selected: _tab,
              onSelected: (i) {
                setState(() => _tab = i);
                if (i == 0) {
                  _addText();
                } else {
                  _toast(l.featureLater);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(String kind) => switch (kind) {
    'video' => Icons.movie_outlined,
    'image' => Icons.image_outlined,
    'audio' => Icons.music_note_outlined,
    'text' => Icons.title,
    'shape' => Icons.category_outlined,
    'group' => Icons.folder_outlined,
    _ => Icons.layers_outlined,
  };
}
