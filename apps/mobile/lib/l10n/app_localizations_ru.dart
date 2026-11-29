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
}
