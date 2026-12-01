import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// "Новый проект" (SCREENS.md §2.3, PRD PRJ-1). Returns settings or null.
Future<ProjectSettings?> showNewProjectSheet(
  BuildContext context, {
  required int nextNumber,
}) {
  return showModalBottomSheet<ProjectSettings>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _NewProjectSheet(nextNumber: nextNumber),
  );
}

class _NewProjectSheet extends StatefulWidget {
  const _NewProjectSheet({required this.nextNumber});
  final int nextNumber;

  @override
  State<_NewProjectSheet> createState() => _NewProjectSheetState();
}

class _NewProjectSheetState extends State<_NewProjectSheet> {
  late final TextEditingController _name;
  (int, int) _aspect = (9, 16);
  int _short = 1080;
  FrameRate _fps = const FrameRate(30, 1);

  static const _aspects = [(9, 16), (16, 9), (1, 1), (4, 5)];
  static const _shorts = [(720, '720p'), (1080, '1080p'), (2160, '4K')];
  static const _rates = [
    FrameRate(24, 1),
    FrameRate(25, 1),
    FrameRate(30, 1),
    FrameRate(30000, 1001),
    FrameRate(50, 1),
    FrameRate(60, 1),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _name = TextEditingController(
      text: L10n.of(context).projectDefaultName(widget.nextNumber),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  (int, int) get _size {
    final (a, b) = _aspect;
    return a <= b ? (_short, _short * b ~/ a) : (_short * a ~/ b, _short);
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    Widget group(String title, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(bottom: EvoSpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: EvoType.caption),
          const SizedBox(height: EvoSpace.s),
          Wrap(spacing: EvoSpace.s, runSpacing: EvoSpace.s, children: chips),
        ],
      ),
    );
    final (w, h) = _size;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        EvoSpace.l,
        0,
        EvoSpace.l,
        EvoSpace.xxl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.newProject, style: EvoType.title),
          const SizedBox(height: EvoSpace.l),
          EvoTextField(controller: _name, label: l.projectName),
          const SizedBox(height: EvoSpace.l),
          group(l.aspectRatio, [
            for (final a in _aspects)
              EvoChip(
                label: '${a.$1}:${a.$2}',
                selected: _aspect == a,
                onTap: () => setState(() => _aspect = a),
              ),
          ]),
          group(l.resolution, [
            for (final (s, label) in _shorts)
              EvoChip(
                label: label,
                selected: _short == s,
                onTap: () => setState(() => _short = s),
              ),
          ]),
          group(l.frameRate, [
            for (final r in _rates)
              EvoChip(
                label: r.den == 1 ? '${r.num}' : r.fps.toStringAsFixed(2),
                selected: _fps == r,
                onTap: () => setState(() => _fps = r),
              ),
          ]),
          Text('$w × $h', style: EvoType.caption),
          const SizedBox(height: EvoSpace.l),
          Row(
            children: [
              Expanded(
                child: EvoButton(
                  label: l.cancel,
                  variant: EvoButtonVariant.secondary,
                  expand: true,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: EvoSpace.m),
              Expanded(
                child: EvoButton(
                  label: l.create,
                  expand: true,
                  onPressed: () => Navigator.pop(
                    context,
                    ProjectSettings(
                      name: _name.text.trim().isEmpty
                          ? l.projectDefaultName(widget.nextNumber)
                          : _name.text.trim(),
                      width: w,
                      height: h,
                      frameRate: _fps,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
