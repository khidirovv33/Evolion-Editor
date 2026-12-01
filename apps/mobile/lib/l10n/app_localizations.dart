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

  /// No description provided for @addTextTile.
  ///
  /// In ru, this message translates to:
  /// **'Текст'**
  String get addTextTile;

  /// No description provided for @addRect.
  ///
  /// In ru, this message translates to:
  /// **'Прямоугольник'**
  String get addRect;

  /// No description provided for @addEllipse.
  ///
  /// In ru, this message translates to:
  /// **'Эллипс'**
  String get addEllipse;

  /// No description provided for @addStar.
  ///
  /// In ru, this message translates to:
  /// **'Звезда'**
  String get addStar;

  /// No description provided for @addSolid.
  ///
  /// In ru, this message translates to:
  /// **'Заливка'**
  String get addSolid;

  /// No description provided for @addLayerRow.
  ///
  /// In ru, this message translates to:
  /// **'Слой'**
  String get addLayerRow;

  /// No description provided for @shapeLayerName.
  ///
  /// In ru, this message translates to:
  /// **'Фигура {n}'**
  String shapeLayerName(int n);

  /// No description provided for @solidLayerName.
  ///
  /// In ru, this message translates to:
  /// **'Заливка {n}'**
  String solidLayerName(int n);

  /// No description provided for @addShapeLabel.
  ///
  /// In ru, this message translates to:
  /// **'добавление фигуры'**
  String get addShapeLabel;

  /// No description provided for @addSolidLabel.
  ///
  /// In ru, this message translates to:
  /// **'добавление заливки'**
  String get addSolidLabel;

  /// No description provided for @duplicateLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'дублирование слоя'**
  String get duplicateLayerLabel;

  /// No description provided for @splitLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'разрезание слоя'**
  String get splitLayerLabel;

  /// No description provided for @renameLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'переименование слоя'**
  String get renameLayerLabel;

  /// No description provided for @visibilityLabel.
  ///
  /// In ru, this message translates to:
  /// **'видимость слоя'**
  String get visibilityLabel;

  /// No description provided for @lockLabel.
  ///
  /// In ru, this message translates to:
  /// **'блокировка слоя'**
  String get lockLabel;

  /// No description provided for @moveLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'перемещение слоя'**
  String get moveLayerLabel;

  /// No description provided for @trimLayerLabel.
  ///
  /// In ru, this message translates to:
  /// **'обрезка слоя'**
  String get trimLayerLabel;

  /// No description provided for @transformLabel.
  ///
  /// In ru, this message translates to:
  /// **'трансформация'**
  String get transformLabel;

  /// No description provided for @changePropertyLabel.
  ///
  /// In ru, this message translates to:
  /// **'изменение «{name}»'**
  String changePropertyLabel(String name);

  /// No description provided for @addKeyLabel.
  ///
  /// In ru, this message translates to:
  /// **'добавление keyframe'**
  String get addKeyLabel;

  /// No description provided for @removeKeyLabel.
  ///
  /// In ru, this message translates to:
  /// **'удаление keyframe'**
  String get removeKeyLabel;

  /// No description provided for @interpLabel.
  ///
  /// In ru, this message translates to:
  /// **'интерполяция'**
  String get interpLabel;

  /// No description provided for @curveLabel.
  ///
  /// In ru, this message translates to:
  /// **'кривая'**
  String get curveLabel;

  /// No description provided for @panelAdd.
  ///
  /// In ru, this message translates to:
  /// **'Добавить слой'**
  String get panelAdd;

  /// No description provided for @panelProperties.
  ///
  /// In ru, this message translates to:
  /// **'Свойства'**
  String get panelProperties;

  /// No description provided for @panelAnimation.
  ///
  /// In ru, this message translates to:
  /// **'Анимация'**
  String get panelAnimation;

  /// No description provided for @panelCurve.
  ///
  /// In ru, this message translates to:
  /// **'Кривая'**
  String get panelCurve;

  /// No description provided for @propPosition.
  ///
  /// In ru, this message translates to:
  /// **'Позиция'**
  String get propPosition;

  /// No description provided for @propPositionX.
  ///
  /// In ru, this message translates to:
  /// **'Позиция X'**
  String get propPositionX;

  /// No description provided for @propPositionY.
  ///
  /// In ru, this message translates to:
  /// **'Позиция Y'**
  String get propPositionY;

  /// No description provided for @propScale.
  ///
  /// In ru, this message translates to:
  /// **'Масштаб'**
  String get propScale;

  /// No description provided for @propRotation.
  ///
  /// In ru, this message translates to:
  /// **'Поворот'**
  String get propRotation;

  /// No description provided for @propOpacity.
  ///
  /// In ru, this message translates to:
  /// **'Прозрачность'**
  String get propOpacity;

  /// No description provided for @propAnchor.
  ///
  /// In ru, this message translates to:
  /// **'Точка привязки'**
  String get propAnchor;

  /// No description provided for @propTextSize.
  ///
  /// In ru, this message translates to:
  /// **'Размер текста'**
  String get propTextSize;

  /// No description provided for @propColor.
  ///
  /// In ru, this message translates to:
  /// **'Цвет'**
  String get propColor;

  /// No description provided for @interpHold.
  ///
  /// In ru, this message translates to:
  /// **'Hold'**
  String get interpHold;

  /// No description provided for @interpLinear.
  ///
  /// In ru, this message translates to:
  /// **'Линейно'**
  String get interpLinear;

  /// No description provided for @interpEaseIn.
  ///
  /// In ru, this message translates to:
  /// **'Ease in'**
  String get interpEaseIn;

  /// No description provided for @interpEaseOut.
  ///
  /// In ru, this message translates to:
  /// **'Ease out'**
  String get interpEaseOut;

  /// No description provided for @interpEaseInOut.
  ///
  /// In ru, this message translates to:
  /// **'Ease in-out'**
  String get interpEaseInOut;

  /// No description provided for @interpCurve.
  ///
  /// In ru, this message translates to:
  /// **'Кривая'**
  String get interpCurve;

  /// No description provided for @presetBack.
  ///
  /// In ru, this message translates to:
  /// **'Back'**
  String get presetBack;

  /// No description provided for @presetOvershoot.
  ///
  /// In ru, this message translates to:
  /// **'Overshoot'**
  String get presetOvershoot;

  /// No description provided for @noAnimatedProps.
  ///
  /// In ru, this message translates to:
  /// **'Нет анимированных свойств. Нажмите ◆ у свойства в «Свойствах».'**
  String get noAnimatedProps;

  /// No description provided for @curveNeedsTwoKeys.
  ///
  /// In ru, this message translates to:
  /// **'Для кривой нужны два keyframe.'**
  String get curveNeedsTwoKeys;

  /// No description provided for @prevKey.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий keyframe'**
  String get prevKey;

  /// No description provided for @nextKey.
  ///
  /// In ru, this message translates to:
  /// **'Следующий keyframe'**
  String get nextKey;

  /// No description provided for @keyCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, =0{Нет keyframes} one{{count} keyframe} few{{count} keyframe} other{{count} keyframes}}'**
  String keyCount(int count);

  /// No description provided for @toStart.
  ///
  /// In ru, this message translates to:
  /// **'В начало'**
  String get toStart;

  /// No description provided for @prevFrame.
  ///
  /// In ru, this message translates to:
  /// **'Кадр назад'**
  String get prevFrame;

  /// No description provided for @play.
  ///
  /// In ru, this message translates to:
  /// **'Воспроизвести'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In ru, this message translates to:
  /// **'Пауза'**
  String get pause;

  /// No description provided for @nextFrame.
  ///
  /// In ru, this message translates to:
  /// **'Кадр вперёд'**
  String get nextFrame;

  /// No description provided for @toEnd.
  ///
  /// In ru, this message translates to:
  /// **'В конец'**
  String get toEnd;

  /// No description provided for @snapOn.
  ///
  /// In ru, this message translates to:
  /// **'Привязка включена'**
  String get snapOn;

  /// No description provided for @snapOff.
  ///
  /// In ru, this message translates to:
  /// **'Привязка выключена'**
  String get snapOff;

  /// No description provided for @zoomIn.
  ///
  /// In ru, this message translates to:
  /// **'Увеличить масштаб'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In ru, this message translates to:
  /// **'Уменьшить масштаб'**
  String get zoomOut;

  /// No description provided for @toolSplit.
  ///
  /// In ru, this message translates to:
  /// **'Разрезать'**
  String get toolSplit;

  /// No description provided for @toolDuplicate.
  ///
  /// In ru, this message translates to:
  /// **'Дублировать'**
  String get toolDuplicate;

  /// No description provided for @toolRename.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать'**
  String get toolRename;

  /// No description provided for @deselect.
  ///
  /// In ru, this message translates to:
  /// **'Снять выделение'**
  String get deselect;

  /// No description provided for @renameTitle.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать слой'**
  String get renameTitle;

  /// No description provided for @done.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get done;

  /// No description provided for @layerLocked.
  ///
  /// In ru, this message translates to:
  /// **'Слой заблокирован'**
  String get layerLocked;

  /// No description provided for @splitOutside.
  ///
  /// In ru, this message translates to:
  /// **'Playhead вне слоя: разрезать нельзя'**
  String get splitOutside;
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
