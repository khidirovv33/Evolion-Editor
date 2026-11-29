import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../editor_state.dart';
import '../model.dart';
import '../theme.dart';
import 'canvas_view.dart';
import 'panels.dart';
import 'timeline_view.dart';

/// Main editor (SCREENS.md §2.5). Returns the edited project on pop.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.project});
  final Project project;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  late final EditorState st = EditorState(widget.project);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int _shownToast = 0;
  String _quality = 'Полное';

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = elapsed - _last;
      _last = elapsed;
      st.advance(dt.inMicroseconds);
    })..start();
    st.addListener(_onState);
  }

  void _onState() {
    if (st.toastSeq != _shownToast && st.toast != null) {
      _shownToast = st.toastSeq;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(st.toast!),
            duration: const Duration(milliseconds: 1400),
          ),
        );
    }
  }

  @override
  void dispose() {
    st.removeListener(_onState);
    _ticker.dispose();
    st.dispose();
    super.dispose();
  }

  void _info(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (st.panel != EditorPanel.none) {
          st.openPanel(EditorPanel.none);
        } else {
          Navigator.of(context).pop(st.project);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: st,
            builder: (context, _) => Column(
              children: [
                _topBar(),
                Expanded(
                  flex: 40,
                  child: Container(
                    color: Colors.black,
                    padding: const EdgeInsets.all(8),
                    child: CanvasView(state: st),
                  ),
                ),
                _transport(),
                _timelineBar(),
                Expanded(
                  flex: 36,
                  child: Stack(
                    children: [
                      Positioned.fill(child: TimelineView(state: st)),
                      if (st.panel != EditorPanel.none)
                        Positioned.fill(child: EditorPanelHost(state: st)),
                    ],
                  ),
                ),
                _bottomBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- top bar

  Widget _topBar() {
    const dense = VisualDensity.compact;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            visualDensity: dense,
            tooltip: 'Назад',
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            onPressed: () => Navigator.of(context).pop(st.project),
          ),
          IconButton(
            visualDensity: dense,
            tooltip: 'Отменить',
            icon: const Icon(Icons.undo),
            onPressed: st.canUndo ? st.undo : null,
          ),
          IconButton(
            visualDensity: dense,
            tooltip: 'Повторить',
            icon: const Icon(Icons.redo),
            onPressed: st.canRedo ? st.redo : null,
          ),
          IconButton(
            visualDensity: dense,
            tooltip: 'Справка',
            icon: const Icon(Icons.help_outline),
            onPressed: _showHelp,
          ),
          const Spacer(),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Evo.textPrimary,
              side: const BorderSide(color: Evo.border),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => setState(() {
              const q = ['Полное', '½', '¼'];
              _quality = q[(q.indexOf(_quality) + 1) % q.length];
              _info(
                'Качество предпросмотра: $_quality (в прототипе не влияет на рендер)',
              );
            }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _resLabel(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_quality != 'Полное')
                  Text(
                    ' $_quality',
                    style: const TextStyle(fontSize: 12, color: Evo.teal),
                  ),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Evo.brightTeal,
              foregroundColor: Evo.graphite,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => _info(
              'Экспорт — шаг 10 роадмапа. Этот прототип проверяет редактор.',
            ),
            icon: const Icon(Icons.ios_share, size: 17),
            label: const Text(
              'Экспорт',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  String _resLabel() {
    final short = st.project.width < st.project.height
        ? st.project.width
        : st.project.height;
    return short >= 2160 ? '4K' : '${short}p';
  }

  void _showHelp() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Text(
          'Холст: касание — выбрать слой, перетаскивание — двигать, два пальца — масштаб и поворот.\n\n'
          'Таймлайн: проведите, чтобы перемотать время; pinch — масштаб времени; '
          'выбранный слой можно тянуть целиком или за края (обрезка); долгое нажатие — поменять порядок.\n\n'
          '◆ рядом со свойством: серый — статично, контур — анимировано, заливка — keyframe в этой точке. '
          'Пока у свойства есть keyframes, любое изменение записывается в keyframe на playhead.',
          style: TextStyle(height: 1.4),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- transport

  Widget _transport() {
    return Container(
      height: 48,
      color: Evo.graphite,
      child: Row(
        children: [
          const SizedBox(width: 12),
          SizedBox(
            width: 118,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  timecode(st.playhead, st.project.fps),
                  style: const TextStyle(
                    fontSize: 13,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  timecode(st.project.duration, st.project.fps),
                  style: const TextStyle(
                    fontSize: 10,
                    color: Evo.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'В начало',
            icon: const Icon(Icons.skip_previous),
            onPressed: () => st.seek(0),
          ),
          IconButton(
            tooltip: 'Кадр назад',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => st.seekFrames(-1),
          ),
          IconButton(
            tooltip: st.playing ? 'Пауза' : 'Воспроизвести',
            iconSize: 34,
            icon: Icon(
              st.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            onPressed: st.togglePlay,
          ),
          IconButton(
            tooltip: 'Кадр вперёд',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => st.seekFrames(1),
          ),
          IconButton(
            tooltip: 'В конец',
            icon: const Icon(Icons.skip_next),
            onPressed: () => st.seek(st.project.duration),
          ),
          const Spacer(),
          const SizedBox(width: 118),
        ],
      ),
    );
  }

  Widget _timelineBar() {
    final l = st.selected;
    return Container(
      height: 38,
      decoration: const BoxDecoration(
        color: Evo.panel,
        border: Border(
          top: BorderSide(color: Evo.border),
          bottom: BorderSide(color: Evo.border),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: st.snapping ? 'Привязка включена' : 'Привязка выключена',
            icon: Icon(
              Icons.u_turn_left,
              size: 20,
              color: st.snapping ? Evo.brightTeal : Evo.textSecondary,
            ),
            onPressed: () {
              st.snapping = !st.snapping;
              st.touch();
            },
          ),
          if (l != null) ...[
            IconButton(
              tooltip: 'Предыдущий keyframe',
              icon: const Icon(Icons.keyboard_arrow_left, size: 20),
              onPressed: () => st.jumpKey(-1),
            ),
            IconButton(
              tooltip: 'Keyframes слоя',
              icon: const Icon(
                Icons.diamond_outlined,
                size: 18,
                color: Evo.brightTeal,
              ),
              onPressed: () => st.openPanel(EditorPanel.animation),
            ),
            IconButton(
              tooltip: 'Следующий keyframe',
              icon: const Icon(Icons.keyboard_arrow_right, size: 20),
              onPressed: () => st.jumpKey(1),
            ),
          ],
          const Spacer(),
          Text(
            shortDuration(st.project.duration),
            style: const TextStyle(color: Evo.textSecondary, fontSize: 11),
          ),
          IconButton(
            tooltip: 'Уменьшить масштаб',
            icon: const Icon(Icons.remove, size: 20),
            onPressed: () {
              st.pxPerSecond = (st.pxPerSecond / 1.5).clamp(12.0, 900.0);
              st.touch();
            },
          ),
          IconButton(
            tooltip: 'Увеличить масштаб',
            icon: const Icon(Icons.add, size: 20),
            onPressed: () {
              st.pxPerSecond = (st.pxPerSecond * 1.5).clamp(12.0, 900.0);
              st.touch();
            },
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ bottom bar

  Widget _bottomBar() {
    final l = st.selected;
    final List<_Tool> tools;
    if (l == null) {
      tools = [
        _Tool(
          Icons.add_box_outlined,
          'Добавить',
          () => st.openPanel(EditorPanel.add),
          active: st.panel == EditorPanel.add,
        ),
        _Tool(
          Icons.content_cut,
          'Монтаж',
          () => _info('Выберите слой, чтобы обрезать или разрезать'),
        ),
        _Tool(Icons.gesture, 'Моушн', () => _info('Пресеты анимаций — P1')),
        _Tool(
          Icons.auto_awesome_outlined,
          'Эффекты',
          () => _info('Каталог эффектов — следующая итерация прототипа'),
        ),
        _Tool(Icons.music_note_outlined, 'Аудио', st.addAudio),
        _Tool(
          Icons.palette_outlined,
          'Цвет',
          () => _info('Экран «Цвет» — P2'),
          dim: true,
        ),
      ];
    } else {
      tools = [
        _Tool(
          Icons.open_with,
          'Свойства',
          () => st.openPanel(EditorPanel.transform),
          active: st.panel == EditorPanel.transform,
          enabled: l.isVisual,
        ),
        _Tool(
          Icons.diamond_outlined,
          'Анимация',
          () => st.openPanel(EditorPanel.animation),
          active:
              st.panel == EditorPanel.animation ||
              st.panel == EditorPanel.curve,
        ),
        if (l.type == LayerType.text)
          _Tool(
            Icons.title,
            'Текст',
            () => st.openPanel(EditorPanel.text),
            active: st.panel == EditorPanel.text,
          ),
        if (l.type == LayerType.shape)
          _Tool(
            Icons.category_outlined,
            'Фигура',
            () => st.openPanel(EditorPanel.shape),
            active: st.panel == EditorPanel.shape,
          ),
        _Tool(
          Icons.content_cut,
          'Разрезать',
          st.splitSelected,
          enabled: st.canSplit,
        ),
        _Tool(
          Icons.auto_awesome_outlined,
          'Эффекты',
          () => _info('Стек эффектов — следующая итерация прототипа'),
          dim: true,
        ),
        _Tool(Icons.copy_all_outlined, 'Дубль', st.duplicateSelected),
        _Tool(Icons.delete_outline, 'Удалить', st.deleteSelected),
      ];
    }
    return Container(
      height: 68,
      decoration: const BoxDecoration(
        color: Evo.graphite,
        border: Border(top: BorderSide(color: Evo.border)),
      ),
      child: Row(
        children: [
          if (l != null)
            IconButton(
              tooltip: 'Снять выделение',
              icon: const Icon(Icons.close, color: Evo.textSecondary),
              onPressed: () => st.select(null),
            ),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              children: [for (final t in tools) _ToolButton(t)],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tool {
  _Tool(
    this.icon,
    this.label,
    this.onTap, {
    this.active = false,
    this.enabled = true,
    this.dim = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active, enabled, dim;
}

class _ToolButton extends StatelessWidget {
  const _ToolButton(this.t);
  final _Tool t;

  @override
  Widget build(BuildContext context) {
    final color = !t.enabled
        ? Evo.textSecondary.withValues(alpha: 0.4)
        : t.active
        ? Evo.brightTeal
        : t.dim
        ? Evo.textSecondary
        : Evo.textPrimary;
    return InkWell(
      onTap: t.enabled ? t.onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(t.icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              t.label,
              style: TextStyle(fontSize: 11, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: t.active ? 26 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: Evo.brightTeal,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
