part of '../main.dart';

// ============================================================
// ЦВЕТА И ШРИФТЫ (макет E)
// ============================================================

/// ПК: панель вкладок слева. На телефоне — нижнее меню; цвета и шрифты общие
bool get isPcUi =>
    !kIsWeb && defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS;

class C {
  static const bg = Color(0xFFF4F4F2); // фон — светло-серый
  static const ink = Color(0xFF111111); // основной текст — чёрный
  static const muted = Color(0xFF5C6066); // второстепенный текст
  static const line = Color(0xFFCFCFCB); // рамки
  static const lineSoft = Color(0xFFE5E4DF); // разделители строк
  static const orange = Color(0xFF7B1E2E); // акцент (бордовый): кнопки и иконки
  static const orangeDark = orange; // предупреждения
  static const graphite = Color(0xFF2F343B); // панель вкладок и тёмные кнопки
  static const gear = Color(0xFFD0485F); // шестерёнка на графитовой панели
  static const tableHead = Color(0xFFF7F8F9); // шапка таблицы
  static const orangeLight = Color(0xFFF28A4B); // акцент на тёмном фоне
  static const green = Color(0xFF1B6B3F);
  static const red = Color(0xFFA11C24);
  static const yellow = Color(0xFF9A6A00); // «ТО просрочено»: тёмно-жёлтый, читается на светлом фоне
  static const camera = Color(0xFF1B1D20);
  static const hover = Color(0x14000000); // серый при наведении
}

/// Шрифт всего приложения (встроен, см. pubspec.yaml → fonts)
const appFont = 'IBM Plex Sans';

// Размеры: текст 11–13, заголовки 13–18. Жирного нет нигде: везде Medium, чтобы текст не был тусклым.
// Экраны задают размер как раньше, а настоящий размер определяется здесь.
double _textSize(double s) => s >= 13 ? 13 : (s >= 12 ? 12 : 11);
double _titleSize(double s) => s >= 26 ? 18 : (s >= 20 ? 15 : 13);
const _weight = FontWeight.w500;

/// Серые подписи темнее, чтобы текст не выглядел тусклым
Color _textColor(Color c) => c == C.muted ? const Color(0xFF454A51) : c;

/// Заголовки
TextStyle cond(double size, {Color color = C.ink}) =>
    TextStyle(fontFamily: appFont, fontSize: _titleSize(size), fontWeight: _weight, color: _textColor(color), height: 1.2);

/// Подписи КАПСОМ с разрядкой
TextStyle caps({double size = 13, Color color = C.muted}) =>
    TextStyle(fontFamily: appFont, fontSize: _textSize(size), fontWeight: _weight, color: _textColor(color), letterSpacing: 0.6);

/// Обычный текст
TextStyle body(double size, {Color color = C.ink}) =>
    TextStyle(fontFamily: appFont, fontSize: _textSize(size), fontWeight: _weight, color: _textColor(color));

/// Инв. номера и даты в таблицах: тот же шрифт, но цифры одной ширины — столбцы ровные
TextStyle mono(double size, {Color color = C.ink}) => TextStyle(
      fontFamily: appFont,
      fontSize: _textSize(size),
      fontWeight: _weight,
      color: _textColor(color),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Стандартные стили Material (диалоги, кнопки, поля, календарь): те же размеры и без жирного
TextTheme appTextTheme() {
  TextStyle s(double size) => TextStyle(fontSize: size, fontWeight: _weight);
  return TextTheme(
    displayLarge: s(16),
    displayMedium: s(16),
    displaySmall: s(16),
    headlineLarge: s(16),
    headlineMedium: s(16),
    headlineSmall: s(16),
    titleLarge: s(16),
    titleMedium: s(13),
    titleSmall: s(13),
    bodyLarge: s(13),
    bodyMedium: s(13),
    bodySmall: s(11),
    labelLarge: s(13),
    labelMedium: s(12),
    labelSmall: s(11),
  );
}

/// Цвет текста статуса оборудования — только для столбца «Статус»
Color statusColor(DisplayStatus s) => switch (s) {
      DisplayStatus.ok => C.green,
      DisplayStatus.needService => C.yellow,
      DisplayStatus.repair => C.red,
      DisplayStatus.stopped => C.muted,
    };
