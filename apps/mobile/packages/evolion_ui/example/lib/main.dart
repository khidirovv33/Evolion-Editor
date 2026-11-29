// Evolion design system gallery: every token and component in its states.
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const GalleryApp());

class GalleryApp extends StatelessWidget {
  const GalleryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Evolion · Design system',
    debugShowCheckedModeBanner: false,
    theme: EvoTheme.dark(),
    home: const GalleryPage(),
  );
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  String aspect = '9:16';
  String colorTab = 'wheels';
  int tab = 0;
  double opacity = 0.85, rotation = 12, temperature = 6, tint = 2;
  EvoKeyState opacityKey = EvoKeyState.onKey,
      rotationKey = EvoKeyState.animated;
  bool smart = true, detail = false;
  bool loading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            EvoSpace.l,
            EvoSpace.l,
            EvoSpace.l,
            EvoSpace.xxxl,
          ),
          children: [
            const EvoLogo(),
            const SizedBox(height: EvoSpace.s),
            Text(
              'Дизайн-система · компоненты и токены',
              style: EvoType.caption,
            ),
            _section('Цвета'),
            _colors(),
            _section('Типографика'),
            Text('Display 28', style: EvoType.display),
            Text('Title 20 · Проекты', style: EvoType.title),
            Text('Heading 16 · Трейлер', style: EvoType.heading),
            Text('Body 14 · Обычный текст интерфейса', style: EvoType.body),
            Text('Label 13 · Подписи свойств', style: EvoType.label),
            Text('Caption 12 · 00:10 · 1080p · 30 fps', style: EvoType.caption),
            Text(
              '00:00:12:18  ← timecode, цифры фиксированной ширины',
              style: EvoType.timecode,
            ),
            _section('Кнопки'),
            Wrap(
              spacing: EvoSpace.s,
              runSpacing: EvoSpace.s,
              children: [
                EvoButton(
                  label: 'Экспорт',
                  icon: Icons.ios_share,
                  onPressed: _toast,
                ),
                EvoButton(
                  label: 'Пустой проект',
                  variant: EvoButtonVariant.secondary,
                  onPressed: _toast,
                ),
                EvoButton(
                  label: 'Подробнее',
                  variant: EvoButtonVariant.ghost,
                  onPressed: _toast,
                ),
                EvoButton(
                  label: 'Удалить',
                  icon: Icons.delete_outline,
                  variant: EvoButtonVariant.danger,
                  onPressed: _toast,
                ),
                const EvoButton(label: 'Недоступно', onPressed: null),
                EvoButton(
                  label: loading ? 'Экспорт…' : 'Нажми: загрузка',
                  loading: loading,
                  size: EvoButtonSize.small,
                  onPressed: () {
                    setState(() => loading = true);
                    Future.delayed(
                      const Duration(seconds: 2),
                      () => mounted ? setState(() => loading = false) : null,
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: EvoSpace.s),
            Row(
              children: [
                EvoIconButton(
                  icon: Icons.undo,
                  tooltip: 'Отменить',
                  onPressed: _toast,
                ),
                const EvoIconButton(
                  icon: Icons.redo,
                  tooltip: 'Повторить (нечего)',
                  onPressed: null,
                ),
                EvoIconButton(
                  icon: Icons.u_turn_left,
                  tooltip: 'Привязка',
                  active: true,
                  onPressed: _toast,
                ),
                EvoIconButton(
                  icon: Icons.help_outline,
                  tooltip: 'Справка',
                  onPressed: _toast,
                ),
              ],
            ),
            _section('Выбор'),
            Wrap(
              spacing: EvoSpace.s,
              runSpacing: EvoSpace.s,
              children: [
                for (final a in ['9:16', '16:9', '1:1', '4:5'])
                  EvoChip(
                    label: a,
                    selected: aspect == a,
                    onTap: () => setState(() => aspect = a),
                  ),
                const EvoChip(label: '8K', selected: false, onTap: null),
              ],
            ),
            const SizedBox(height: EvoSpace.m),
            EvoSegmented<String>(
              items: const [
                ('basic', 'Базовая'),
                ('curves', 'Кривые'),
                ('wheels', 'Колёса'),
                ('hsl', 'HSL'),
                ('lut', 'LUT'),
              ],
              value: colorTab,
              onChanged: (v) => setState(() => colorTab = v),
            ),
            const SizedBox(height: EvoSpace.m),
            ClipRRect(
              borderRadius: BorderRadius.circular(EvoRadius.m),
              child: EvoBottomTabs(
                items: const [
                  EvoTabItem(icon: Icons.content_cut, label: 'Монтаж'),
                  EvoTabItem(icon: Icons.gesture, label: 'Моушн'),
                  EvoTabItem(
                    icon: Icons.auto_awesome_outlined,
                    label: 'Эффекты',
                  ),
                  EvoTabItem(icon: Icons.music_note_outlined, label: 'Аудио'),
                  EvoTabItem(
                    icon: Icons.palette_outlined,
                    label: 'Цвет',
                    badge: 'P2',
                  ),
                  EvoTabItem(
                    icon: Icons.auto_awesome,
                    label: 'AI Studio',
                    enabled: false,
                  ),
                ],
                selected: tab,
                onSelected: (i) => setState(() => tab = i),
              ),
            ),
            _section('Свойства и keyframes'),
            Text(
              '◆ серый — статично · контур — анимировано · заливка — keyframe здесь. Двойное касание по названию или значению — сброс.',
              style: EvoType.caption,
            ),
            EvoPropertySlider(
              label: 'Прозрачность',
              value: opacity,
              min: 0,
              max: 1,
              defaultValue: 1,
              format: (v) => '${(v * 100).round()}%',
              keyState: opacityKey,
              onKeyPressed: () =>
                  setState(() => opacityKey = _nextKey(opacityKey)),
              onChanged: (v) => setState(() => opacity = v),
            ),
            EvoPropertySlider(
              label: 'Поворот',
              value: rotation,
              min: -180,
              max: 180,
              defaultValue: 0,
              format: (v) => '${v.toStringAsFixed(1)}°',
              keyState: rotationKey,
              onKeyPressed: () =>
                  setState(() => rotationKey = _nextKey(rotationKey)),
              onChanged: (v) => setState(() => rotation = v),
            ),
            EvoPropertySlider(
              label: 'Температура',
              value: temperature,
              min: -100,
              max: 100,
              defaultValue: 0,
              format: (v) => '${v > 0 ? '+' : ''}${v.round()}',
              keyState: EvoKeyState.none,
              onKeyPressed: () {},
              trackGradient: EvoColors.temperatureTrack,
              onChanged: (v) => setState(() => temperature = v),
            ),
            EvoPropertySlider(
              label: 'Оттенок',
              value: tint,
              min: -100,
              max: 100,
              defaultValue: 0,
              format: (v) => '${v > 0 ? '+' : ''}${v.round()}',
              trackGradient: EvoColors.tintTrack,
              onChanged: (v) => setState(() => tint = v),
            ),
            const EvoPropertySlider(
              label: 'Заблокировано',
              value: 0.5,
              min: 0,
              max: 1,
              enabled: false,
              onChanged: _noop,
            ),
            _section('Поверхности'),
            SizedBox(
              height: 150,
              child: Row(
                children: [
                  Expanded(
                    child: EvoActionCard(
                      icon: Icons.add,
                      title: 'Новый проект',
                      primary: true,
                      onTap: _toast,
                    ),
                  ),
                  const SizedBox(width: EvoSpace.m),
                  Expanded(
                    child: EvoActionCard(
                      icon: Icons.auto_awesome,
                      title: 'AI Studio',
                      badge: 'Скоро',
                      onTap: _toast,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: EvoSpace.m),
            Row(
              children: [
                Expanded(
                  child: EvoTile(
                    icon: Icons.video_library_outlined,
                    label: 'Импорт',
                    onTap: _toast,
                  ),
                ),
                const SizedBox(width: EvoSpace.s + 2),
                Expanded(
                  child: EvoTile(
                    icon: Icons.animation,
                    label: 'Пресеты',
                    onTap: _toast,
                  ),
                ),
                const SizedBox(width: EvoSpace.s + 2),
                Expanded(
                  child: EvoTile(
                    icon: Icons.font_download_outlined,
                    label: 'Шрифты',
                    onTap: _toast,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EvoSpace.m),
            EvoListRow(
              title: 'Трейлер',
              subtitle: '00:10 · 1080p · 30 fps',
              leading: Container(
                width: 96,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF123A44), EvoColors.brightTeal],
                  ),
                  borderRadius: BorderRadius.circular(EvoRadius.s),
                ),
              ),
              trailing: EvoIconButton(
                icon: Icons.more_vert,
                tooltip: 'Меню проекта',
                onPressed: _toast,
              ),
              onTap: _toast,
            ),
            const SizedBox(height: EvoSpace.m),
            SizedBox(
              height: 200,
              child: EvoPanel(
                title: 'Трансформация',
                onBack: _toast,
                onDone: _toast,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: EvoSpace.l),
                  children: const [
                    EvoPropertySlider(
                      label: 'Позиция X',
                      value: 540,
                      min: 0,
                      max: 1080,
                      onChanged: _noop,
                    ),
                    EvoPropertySlider(
                      label: 'Масштаб',
                      value: 1,
                      min: 0,
                      max: 4,
                      onChanged: _noop,
                    ),
                  ],
                ),
              ),
            ),
            _section('Ввод'),
            const EvoTextField(label: 'Название проекта', hint: 'Проект 4'),
            const SizedBox(height: EvoSpace.m),
            const EvoTextField(
              label: 'Битрейт, Мбит/с',
              error: 'Допустимо от 1 до 200',
            ),
            const SizedBox(height: EvoSpace.s),
            EvoSwitchRow(
              label: 'Smart Composition',
              description: 'AI Enhance',
              value: smart,
              onChanged: (v) => setState(() => smart = v),
            ),
            EvoSwitchRow(
              label: 'Detail Boost',
              value: detail,
              onChanged: (v) => setState(() => detail = v),
            ),
            const EvoSwitchRow(
              label: 'Недоступно',
              value: false,
              onChanged: null,
            ),
            _section('Бейджи'),
            const Wrap(
              spacing: EvoSpace.s,
              children: [
                EvoBadge('Скоро'),
                EvoBadge('P2', color: EvoColors.textSecondary),
                EvoBadge('Новое', color: EvoColors.violet),
                EvoBadge('Ошибка', color: EvoColors.danger),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static void _noop(double _) {}

  EvoKeyState _nextKey(EvoKeyState s) => switch (s) {
    EvoKeyState.none => EvoKeyState.onKey,
    EvoKeyState.onKey => EvoKeyState.none,
    EvoKeyState.animated => EvoKeyState.onKey,
  };

  void _toast() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Нажато'),
        duration: Duration(milliseconds: 900),
      ),
    );

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: EvoSpace.xxxl, bottom: EvoSpace.m),
    child: Text(title, style: EvoType.title),
  );

  Widget _colors() {
    const swatches = <(String, Color)>[
      ('graphite', EvoColors.graphite),
      ('surface', EvoColors.surface),
      ('raised', EvoColors.surfaceRaised),
      ('overlay', EvoColors.surfaceOverlay),
      ('teal', EvoColors.teal),
      ('brightTeal', EvoColors.brightTeal),
      ('textPrimary', EvoColors.textPrimary),
      ('textSecondary', EvoColors.textSecondary),
      ('textTertiary', EvoColors.textTertiary),
      ('borderStrong', EvoColors.borderStrong),
      ('danger', EvoColors.danger),
      ('warning', EvoColors.warning),
      ('success', EvoColors.success),
      ('violet', EvoColors.violet),
      ('layerText', EvoColors.layerText),
      ('layerShape', EvoColors.layerShape),
      ('layerEffect', EvoColors.layerEffect),
      ('layerAudio', EvoColors.layerAudio),
    ];
    return Wrap(
      spacing: EvoSpace.s,
      runSpacing: EvoSpace.s,
      children: [
        for (final (name, c) in swatches)
          SizedBox(
            width: 76,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(EvoRadius.s),
                    border: Border.all(color: EvoColors.borderSubtle),
                  ),
                ),
                const SizedBox(height: EvoSpace.xs),
                Text(
                  name,
                  style: EvoType.micro,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '#${c.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                  style: EvoType.micro.copyWith(color: EvoColors.textTertiary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
