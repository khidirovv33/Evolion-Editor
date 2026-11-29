import 'dart:async';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/engine_scope.dart';
import '../../app/format.dart';
import '../../app/log.dart';
import '../../l10n/app_localizations.dart';
import '../editor/editor_screen.dart';
import '../settings/settings_screen.dart';
import 'new_project_sheet.dart';

/// Home (SCREENS.md §2.2).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ProjectSummary> _projects = const [];
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _reload();
    }
  }

  void _reload() {
    try {
      final list = EngineScope.of(context).engine.listProjects()
        ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
      setState(() => _projects = list);
    } on EngineException catch (e) {
      Log.error('home', 'list projects failed: ${e.status.name}');
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _newProject() async {
    final settings = await showNewProjectSheet(
      context,
      nextNumber: _projects.length + 1,
    );
    if (settings == null || !mounted) return;
    final project = EngineScope.of(context).engine.createProject(settings);
    await _openEditor(project);
  }

  Future<void> _open(ProjectSummary s) async {
    try {
      await _openEditor(EngineScope.of(context).engine.openProject(s.path));
    } on EngineException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _openEditor(EvoProject project) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EditorScreen(project: project)),
    );
    project.close();
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final scope = EngineScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            if (!scope.real)
              SliverToBoxAdapter(
                child: Container(
                  color: EvoColors.warning.withValues(alpha: 0.16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: EvoSpace.l,
                    vertical: EvoSpace.s,
                  ),
                  child: Text(
                    l.demoMode,
                    style: EvoType.caption.copyWith(color: EvoColors.warning),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                EvoSpace.l,
                EvoSpace.xl,
                EvoSpace.s,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const EvoLogo(),
                    const Spacer(),
                    EvoIconButton(
                      icon: Icons.settings_outlined,
                      tooltip: l.settings,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                EvoSpace.l,
                EvoSpace.xxl,
                EvoSpace.l,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: 150,
                  child: Row(
                    children: [
                      Expanded(
                        child: EvoActionCard(
                          icon: Icons.add,
                          title: l.newProject,
                          primary: true,
                          onTap: _newProject,
                        ),
                      ),
                      const SizedBox(width: EvoSpace.m),
                      Expanded(
                        child: EvoActionCard(
                          icon: Icons.auto_awesome,
                          title: l.aiStudio,
                          badge: l.soon,
                          onTap: () => _snack(l.aiStudioSoon),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                EvoSpace.l,
                EvoSpace.m,
                EvoSpace.l,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: EvoTile(
                        icon: Icons.video_library_outlined,
                        label: l.tileImport,
                        onTap: () => _snack(l.featureLater),
                      ),
                    ),
                    const SizedBox(width: EvoSpace.s + 2),
                    Expanded(
                      child: EvoTile(
                        icon: Icons.animation,
                        label: l.tilePresets,
                        onTap: () => _snack(l.featureLater),
                      ),
                    ),
                    const SizedBox(width: EvoSpace.s + 2),
                    Expanded(
                      child: EvoTile(
                        icon: Icons.font_download_outlined,
                        label: l.tileFonts,
                        onTap: () => _snack(l.featureLater),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                EvoSpace.l,
                EvoSpace.xxl,
                EvoSpace.l,
                EvoSpace.s,
              ),
              sliver: SliverToBoxAdapter(
                child: Text(l.projects, style: EvoType.title),
              ),
            ),
            if (_projects.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(EvoSpace.xxl),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.movie_creation_outlined,
                        size: 48,
                        color: EvoColors.textSecondary,
                      ),
                      const SizedBox(height: EvoSpace.m),
                      Text(l.noProjectsTitle, style: EvoType.heading),
                      const SizedBox(height: EvoSpace.xs),
                      Text(
                        l.noProjectsBody,
                        style: EvoType.caption,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EvoSpace.l),
                      EvoButton(
                        label: l.createProject,
                        icon: Icons.add,
                        onPressed: _newProject,
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  EvoSpace.l,
                  0,
                  EvoSpace.l,
                  EvoSpace.xxl,
                ),
                sliver: SliverList.separated(
                  itemCount: _projects.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: EvoSpace.s + 2),
                  itemBuilder: (context, i) {
                    final p = _projects[i];
                    return EvoListRow(
                      title: p.name,
                      subtitle: l.durationMeta(
                        formatDuration(p.duration),
                        formatResolution(p.width, p.height),
                        formatFps(p.frameRate),
                      ),
                      leading: _Thumb(width: p.width, height: p.height),
                      onTap: () => _open(p),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder thumbnail in the project's aspect ratio until the engine
/// renders real ones (step 06).
class _Thumb extends StatelessWidget {
  const _Thumb({required this.width, required this.height});
  final int width, height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(EvoRadius.s),
      ),
      alignment: Alignment.center,
      child: AspectRatio(
        aspectRatio: width / (height == 0 ? 1 : height),
        child: Container(
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF123A44), EvoColors.graphite],
            ),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}
