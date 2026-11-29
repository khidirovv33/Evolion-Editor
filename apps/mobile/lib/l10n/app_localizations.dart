import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L10n
/// returned by `L10n.of(context)`.
///
/// Applications need to include `L10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L10n.localizationsDelegates,
///   supportedLocales: L10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L10n.supportedLocales
/// property.
abstract class L10n {
  L10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L10n of(BuildContext context) {
    return Localizations.of<L10n>(context, L10n)!;
  }

  static const LocalizationsDelegate<L10n> delegate = _L10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In ru, this message translates to:
  /// **'Evolion Editor'**
  String get appTitle;

  /// No description provided for @newProject.
  ///
  /// In ru, this message translates to:
  /// **'Новый проект'**
  String get newProject;

  /// No description provided for @aiStudio.
  ///
  /// In ru, this message translates to:
  /// **'AI Studio'**
  String get aiStudio;

  /// No description provided for @soon.
  ///
  /// In ru, this message translates to:
  /// **'Скоро'**
  String get soon;

  /// No description provided for @aiStudioSoon.
  ///
  /// In ru, this message translates to:
  /// **'AI Studio появится после основного редактора и Motion'**
  String get aiStudioSoon;

  /// No description provided for @tileImport.
  ///
  /// In ru, this message translates to:
  /// **'Импорт'**
  String get tileImport;

  /// No description provided for @tilePresets.
  ///
  /// In ru, this message translates to:
  /// **'Пресеты'**
  String get tilePresets;

  /// No description provided for @tileFonts.
  ///
  /// In ru, this message translates to:
  /// **'Шрифты'**
  String get tileFonts;

  /// No description provided for @projects.
  ///
  /// In ru, this message translates to:
  /// **'Проекты'**
  String get projects;

  /// No description provided for @noProjectsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Создайте первый проект'**
  String get noProjectsTitle;

  /// No description provided for @noProjectsBody.
  ///
  /// In ru, this message translates to:
  /// **'Проекты хранятся на устройстве и сохраняются автоматически.'**
  String get noProjectsBody;

  /// No description provided for @createProject.
  ///
  /// In ru, this message translates to:
  /// **'Создать проект'**
  String get createProject;

  /// No description provided for @settings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settings;

  /// No description provided for @aspectRatio.
  ///
  /// In ru, this message translates to:
  /// **'Соотношение сторон'**
  String get aspectRatio;

  /// No description provided for @resolution.
  ///
  /// In ru, this message translates to:
  /// **'Разрешение'**
  String get resolution;

  /// No description provided for @frameRate.
  ///
  /// In ru, this message translates to:
  /// **'Частота кадров'**
  String get frameRate;

  /// No description provided for @projectName.
  ///
  /// In ru, this message translates to:
  /// **'Название проекта'**
  String get projectName;

  /// No description provided for @projectDefaultName.
  ///
  /// In ru, this message translates to:
  /// **'Проект {n}'**
  String projectDefaultName(int n);

  /// No description provided for @create.
  ///
  /// In ru, this message translates to:
  /// **'Создать'**
  String get create;

  /// No description provided for @cancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get cancel;

  /// No description provided for @back.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get back;

  /// No description provided for @undo.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get undo;

  /// No description provided for @redo.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get redo;

  /// No description provided for @help.
  ///
  /// In ru, this message translates to:
  /// **'Справка'**
  String get help;

  /// No description provided for @export.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт'**
  String get export;

  /// No description provided for @undone.
  ///
  /// In ru, this message translates to:
  /// **'Отменено: {label}'**
  String undone(String label);

  /// No description provided for @redone.
  ///
  /// In ru, this message translates to:
  /// **'Повторено: {label}'**
  String redone(String label);

  /// No description provided for @previewComingTitle.
  ///
  /// In ru, this message translates to:
  /// **'Предпросмотр'**
  String get previewComingTitle;

  /// No description provided for @previewComingBody.
  ///
  /// In ru, this message translates to:
  /// **'Кадры из ядра появятся на шаге 06 (рендер на видеокарте).'**
  String get previewComingBody;

  /// No description provided for @layers.
  ///
  /// In ru, this message translates to:
  /// **'Слои'**
  String get layers;

  /// No description provided for @noLayers.
  ///
  /// In ru, this message translates to:
  /// **'Пока нет слоёв. Нажмите «Добавить».'**
  String get noLayers;

  /// No description provided for @addText.
  ///
  /// In ru, this message translates to:
  /// **'Добавить текст'**
  String get addText;

  /// No description provided for @tabEdit.
  ///
  /// In ru, this message translates to:
  /// **'Монтаж'**
  String get tabEdit;

  /// No description provided for @tabMotion.
  ///
  /// In ru, this message translates to:
  /// **'Моушн'**
  String get tabMotion;

  /// No description provided for @tabEffects.
  ///
  /// In ru, this message translates to:
  /// **'Эффекты'**
  String get tabEffects;

  /// No description provided for @tabAudio.
  ///
  /// In ru, this message translates to:
  /// **'Аудио'**
  String get tabAudio;

  /// No description provided for @tabColor.
  ///
  /// In ru, this message translates to:
  /// **'Цвет'**
  String get tabColor;

  /// No description provided for @tabAdd.
  ///
  /// In ru, this message translates to:
  /// **'Добавить'**
  String get tabAdd;

  /// No description provided for @featureLater.
  ///
  /// In ru, this message translates to:
  /// **'Появится на следующих шагах'**
  String get featureLater;

  /// No description provided for @demoMode.
  ///
  /// In ru, this message translates to:
  /// **'Демо-режим: ядро не загрузилось, проекты хранятся только в памяти'**
  String get demoMode;

  /// No description provided for @language.
  ///
  /// In ru, this message translates to:
  /// **'Язык'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In ru, this message translates to:
  /// **'Как в системе'**
  String get languageSystem;

  /// No description provided for @about.
  ///
  /// In ru, this message translates to:
  /// **'О приложении'**
  String get about;

  /// No description provided for @licenses.
  ///
  /// In ru, this message translates to:
  /// **'Лицензии'**
  String get licenses;

  /// No description provided for @engineReal.
  ///
  /// In ru, this message translates to:
  /// **'Ядро: C++ (API v{version})'**
  String engineReal(int version);

  /// No description provided for @engineFake.
  ///
  /// In ru, this message translates to:
  /// **'Ядро: демо (в памяти)'**
  String get engineFake;

  /// No description provided for @textLayerName.
  ///
  /// In ru, this message translates to:
  /// **'Текст {n}'**
  String textLayerName(int n);

  /// No description provided for @addTextLabel.
  ///
  /// In ru, this message translates to:
  /// **'добавление текста'**
  String get addTextLabel;

  /// No description provided for @deleteLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'удаление слоя'**
  String get deleteLayerLabel;

  /// No description provided for @delete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get delete;

  /// No description provided for @durationMeta.
  ///
  /// In ru, this message translates to:
  /// **'{duration} · {resolution} · {fps} fps'**
  String durationMeta(String duration, String resolution, String fps);
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  Future<L10n> load(Locale locale) {
    return SynchronousFuture<L10n>(lookupL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_L10nDelegate old) => false;
}

L10n lookupL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return L10nEn();
    case 'ru':
      return L10nRu();
  }

  throw FlutterError(
    'L10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
