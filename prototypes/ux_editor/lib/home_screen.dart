import 'package:material_ui/material_ui.dart';

import 'editor/canvas_view.dart';
import 'editor/editor_screen.dart';
import 'editor_state.dart';
import 'model.dart';
import 'theme.dart';

/// Home (SCREENS.md §2.2).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final List<Project> _projects = [
    demoProject(),
    demoProject()
      ..name = 'Путешествие'
      ..layers.removeAt(0),
    demoProject()
      ..name = 'Реклама'
      ..width = 1080
      ..height = 1080,
  ];

  Future<void> _open(Project p) async {
    final result = await Navigator.of(context).push<Project>(
      MaterialPageRoute(builder: (_) => EditorScreen(project: p)),
    );
    if (result != null && mounted) {
      setState(() {
        final i = _projects.indexOf(p);
        if (i >= 0) {
          _projects[i] = result;
        } else {
          _projects.insert(0, result);
        }
      });
    }
  }

  void _soon(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(what)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const EvoLogo(),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Настройки',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => _soon(
                        'Настройки приложения — не входят в прототип редактора',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: 150,
                  child: Row(
                    children: [
                      Expanded(
                        child: _BigCard(
                          icon: Icons.add,
                          title: 'Новый проект',
                          primary: true,
                          onTap: _newProject,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _BigCard(
                          icon: Icons.auto_awesome,
                          title: 'AI Studio',
                          badge: 'Скоро',
                          onTap: () => _soon(
                            'AI Studio появится после основного редактора и Motion',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    _Tile(
                      Icons.video_library_outlined,
                      'Импорт',
                      () => _create(1080, 1920, 30, withMedia: true),
                    ),
                    const SizedBox(width: 10),
                    _Tile(
                      Icons.animation,
                      'Пресеты',
                      () => _soon('Пресеты анимаций — P1'),
                    ),
                    const SizedBox(width: 10),
                    _Tile(
                      Icons.font_download_outlined,
                      'Шрифты',
                      () => _soon('Импорт шрифтов — P1'),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 26, 8, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const Text(
                      'Проекты',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Сортировка',
                      icon: const Icon(Icons.sort),
                      onPressed: () => setState(
                        () =>
                            _projects.sort((a, b) => a.name.compareTo(b.name)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_projects.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.movie_creation_outlined,
                        size: 48,
                        color: Evo.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Пока нет проектов',
                        style: TextStyle(color: Evo.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _newProject,
                        child: const Text('Создать первый проект'),
                      ),
                    ],
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              sliver: SliverList.separated(
                itemCount: _projects.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _ProjectRow(
                  project: _projects[i],
                  onTap: () => _open(_projects[i]),
                  onMenu: () => _menu(_projects[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _menu(Project p) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.copy_all_outlined),
            title: const Text('Дублировать'),
            onTap: () {
              Navigator.pop(ctx);
              setState(
                () => _projects.insert(
                  _projects.indexOf(p) + 1,
                  p.copy()..name = '${p.name} копия',
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Evo.danger),
            title: const Text('Удалить', style: TextStyle(color: Evo.danger)),
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _projects.remove(p));
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  void _create(int w, int h, int fps, {required bool withMedia}) {
    final p = Project(
      name: 'Проект ${_projects.length + 1}',
      width: w,
      height: h,
      fps: fps,
    );
    if (withMedia) {
      final st = EditorState(p)..addMedia(LayerType.video);
      st.dispose();
    }
    _open(p);
  }

  void _newProject() {
    var aspect = '9:16';
    var res = 1080;
    var fps = 30;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget group(String title, List<Widget> chips) => Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Evo.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: chips),
              ],
            ),
          );
          (int, int) dims() {
            final (a, b) = switch (aspect) {
              '16:9' => (16, 9),
              '1:1' => (1, 1),
              '4:5' => (4, 5),
              _ => (9, 16),
            };
            final short = res;
            return a <= b ? (short, short * b ~/ a) : (short * a ~/ b, short);
          }

          void go(bool media) {
            Navigator.pop(ctx);
            final (w, h) = dims();
            _create(w, h, fps, withMedia: media);
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Новый проект',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 18),
                group('Соотношение сторон', [
                  for (final a in ['9:16', '16:9', '1:1', '4:5'])
                    EvoChip(
                      label: a,
                      selected: aspect == a,
                      onTap: () => set(() => aspect = a),
                    ),
                ]),
                group('Разрешение', [
                  for (final (r, label) in const [
                    (720, '720p'),
                    (1080, '1080p'),
                    (2160, '4K'),
                  ])
                    EvoChip(
                      label: label,
                      selected: res == r,
                      onTap: () => set(() => res = r),
                    ),
                ]),
                group('Частота кадров', [
                  for (final f in [24, 25, 30, 50, 60])
                    EvoChip(
                      label: '$f fps',
                      selected: fps == f,
                      onTap: () => set(() => fps = f),
                    ),
                ]),
                Text(
                  '${dims().$1} × ${dims().$2}',
                  style: const TextStyle(
                    color: Evo.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => go(false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        child: const Text('Пустой проект'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => go(true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: Evo.brightTeal,
                          foregroundColor: Evo.graphite,
                        ),
                        child: const Text('Добавить медиа'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BigCard extends StatelessWidget {
  const _BigCard({
    required this.icon,
    required this.title,
    required this.onTap,
    this.primary = false,
    this.badge,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool primary;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Evo.radius),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Evo.radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: primary
                  ? const [Color(0xFF2FB6A3), Color(0xFF1C6E66)]
                  : const [Color(0xFF1D3A3D), Color(0xFF15282B)],
            ),
            border: Border.all(color: primary ? Evo.teal : Evo.border),
          ),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primary
                            ? Colors.white.withValues(alpha: 0.9)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        icon,
                        size: 30,
                        color: primary
                            ? const Color(0xFF1C6E66)
                            : Evo.brightTeal,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Evo.teal.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Evo.brightTeal,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 76,
          decoration: BoxDecoration(
            color: Evo.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Evo.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Evo.textPrimary),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
    required this.project,
    required this.onTap,
    required this.onMenu,
  });
  final Project project;
  final VoidCallback onTap, onMenu;

  @override
  Widget build(BuildContext context) {
    final p = project;
    final short = p.width < p.height ? p.width : p.height;
    final res = short >= 2160 ? '4K' : '${short}p';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Evo.panel,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            SizedBox(width: 112, height: 64, child: ProjectThumb(project: p)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${timecode(p.duration, p.fps).substring(3, 8)} · $res · ${p.fps} fps',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Evo.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(icon: const Icon(Icons.more_vert), onPressed: onMenu),
          ],
        ),
      ),
    );
  }
}
