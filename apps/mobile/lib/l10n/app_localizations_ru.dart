// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class L10nRu extends L10n {
  L10nRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Evolion Editor';

  @override
  String get newProject => 'Новый проект';

  @override
  String get aiStudio => 'AI Studio';

  @override
  String get soon => 'Скоро';

  @override
  String get aiStudioSoon =>
      'AI Studio появится после основного редактора и Motion';

  @override
  String get tileImport => 'Импорт';

  @override
  String get tilePresets => 'Пресеты';

  @override
  String get tileFonts => 'Шрифты';

  @override
  String get projects => 'Проекты';

  @override
  String get noProjectsTitle => 'Создайте первый проект';

  @override
  String get noProjectsBody =>
      'Проекты хранятся на устройстве и сохраняются автоматически.';

  @override
  String get createProject => 'Создать проект';

  @override
  String get settings => 'Настройки';

  @override
  String get aspectRatio => 'Соотношение сторон';

  @override
  String get resolution => 'Разрешение';

  @override
  String get frameRate => 'Частота кадров';

  @override
  String get projectName => 'Название проекта';

  @override
  String projectDefaultName(int n) {
    return 'Проект $n';
  }

  @override
  String get create => 'Создать';

  @override
  String get cancel => 'Отмена';

  @override
  String get back => 'Назад';

  @override
  String get undo => 'Отменить';

  @override
  String get redo => 'Повторить';

  @override
  String get help => 'Справка';

  @override
  String get export => 'Экспорт';

  @override
  String undone(String label) {
    return 'Отменено: $label';
  }

  @override
  String redone(String label) {
    return 'Повторено: $label';
  }

  @override
  String get previewComingTitle => 'Предпросмотр';

  @override
  String get previewComingBody =>
      'Кадры из ядра появятся на шаге 06 (рендер на видеокарте).';

  @override
  String get layers => 'Слои';

  @override
  String get noLayers => 'Пока нет слоёв. Нажмите «Добавить».';

  @override
  String get addText => 'Добавить текст';

  @override
  String get tabEdit => 'Монтаж';

  @override
  String get tabMotion => 'Моушн';

  @override
  String get tabEffects => 'Эффекты';

  @override
  String get tabAudio => 'Аудио';

  @override
  String get tabColor => 'Цвет';

  @override
  String get tabAdd => 'Добавить';

  @override
  String get featureLater => 'Появится на следующих шагах';

  @override
  String get demoMode =>
      'Демо-режим: ядро не загрузилось, проекты хранятся только в памяти';

  @override
  String get language => 'Язык';

  @override
  String get languageSystem => 'Как в системе';

  @override
  String get about => 'О приложении';

  @override
  String get licenses => 'Лицензии';

  @override
  String engineReal(int version) {
    return 'Ядро: C++ (API v$version)';
  }

  @override
  String get engineFake => 'Ядро: демо (в памяти)';

  @override
  String textLayerName(int n) {
    return 'Текст $n';
  }

  @override
  String get addTextLabel => 'добавление текста';

  @override
  String get deleteLayerLabel => 'удаление слоя';

  @override
  String get delete => 'Удалить';

  @override
  String durationMeta(String duration, String resolution, String fps) {
    return '$duration · $resolution · $fps fps';
  }

  @override
  String get addTextTile => 'Текст';

  @override
  String get addRect => 'Прямоугольник';

  @override
  String get addEllipse => 'Эллипс';

  @override
  String get addStar => 'Звезда';

  @override
  String get addSolid => 'Заливка';

  @override
  String get addLayerRow => 'Слой';

  @override
  String shapeLayerName(int n) {
    return 'Фигура $n';
  }

  @override
  String solidLayerName(int n) {
    return 'Заливка $n';
  }

  @override
  String get addShapeLabel => 'добавление фигуры';

  @override
  String get addSolidLabel => 'добавление заливки';

  @override
  String get duplicateLayerLabel => 'дублирование слоя';

  @override
  String get splitLayerLabel => 'разрезание слоя';

  @override
  String get renameLayerLabel => 'переименование слоя';

  @override
  String get visibilityLabel => 'видимость слоя';

  @override
  String get lockLabel => 'блокировка слоя';

  @override
  String get moveLayerLabel => 'перемещение слоя';

  @override
  String get trimLayerLabel => 'обрезка слоя';

  @override
  String get transformLabel => 'трансформация';

  @override
  String changePropertyLabel(String name) {
    return 'изменение «$name»';
  }

  @override
  String get addKeyLabel => 'добавление keyframe';

  @override
  String get removeKeyLabel => 'удаление keyframe';

  @override
  String get interpLabel => 'интерполяция';

  @override
  String get curveLabel => 'кривая';

  @override
  String get panelAdd => 'Добавить слой';

  @override
  String get panelProperties => 'Свойства';

  @override
  String get panelAnimation => 'Анимация';

  @override
  String get panelCurve => 'Кривая';

  @override
  String get propPosition => 'Позиция';

  @override
  String get propPositionX => 'Позиция X';

  @override
  String get propPositionY => 'Позиция Y';

  @override
  String get propScale => 'Масштаб';

  @override
  String get propRotation => 'Поворот';

  @override
  String get propOpacity => 'Прозрачность';

  @override
  String get propAnchor => 'Точка привязки';

  @override
  String get propTextSize => 'Размер текста';

  @override
  String get propColor => 'Цвет';

  @override
  String get interpHold => 'Hold';

  @override
  String get interpLinear => 'Линейно';

  @override
  String get interpEaseIn => 'Ease in';

  @override
  String get interpEaseOut => 'Ease out';

  @override
  String get interpEaseInOut => 'Ease in-out';

  @override
  String get interpCurve => 'Кривая';

  @override
  String get presetBack => 'Back';

  @override
  String get presetOvershoot => 'Overshoot';

  @override
  String get noAnimatedProps =>
      'Нет анимированных свойств. Нажмите ◆ у свойства в «Свойствах».';

  @override
  String get curveNeedsTwoKeys => 'Для кривой нужны два keyframe.';

  @override
  String get prevKey => 'Предыдущий keyframe';

  @override
  String get nextKey => 'Следующий keyframe';

  @override
  String keyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count keyframes',
      few: '$count keyframe',
      one: '$count keyframe',
      zero: 'Нет keyframes',
    );
    return '$_temp0';
  }

  @override
  String get toStart => 'В начало';

  @override
  String get prevFrame => 'Кадр назад';

  @override
  String get play => 'Воспроизвести';

  @override
  String get pause => 'Пауза';

  @override
  String get nextFrame => 'Кадр вперёд';

  @override
  String get toEnd => 'В конец';

  @override
  String get snapOn => 'Привязка включена';

  @override
  String get snapOff => 'Привязка выключена';

  @override
  String get zoomIn => 'Увеличить масштаб';

  @override
  String get zoomOut => 'Уменьшить масштаб';

  @override
  String get toolSplit => 'Разрезать';

  @override
  String get toolDuplicate => 'Дублировать';

  @override
  String get toolRename => 'Переименовать';

  @override
  String get deselect => 'Снять выделение';

  @override
  String get renameTitle => 'Переименовать слой';

  @override
  String get done => 'Готово';

  @override
  String get layerLocked => 'Слой заблокирован';

  @override
  String get splitOutside => 'Playhead вне слоя: разрезать нельзя';
}
