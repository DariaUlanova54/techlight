part of '../main.dart';

// ============================================================
// СПРАВОЧНИКИ И ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
// ============================================================

const serviceIntervals = {
  30: 'Раз в месяц',
  90: 'Раз в 3 месяца',
  180: 'Раз в 6 месяцев',
  365: 'Раз в год',
};

const workUnits = [
  'Коробка скоростей',
  'Шпиндель',
  'Главный привод',
  'Суппорт',
  'Электрика',
  'Гидравлика',
  'Система смазки',
  'Весь станок',
  'Другое',
];

/// Общие критерии, которые есть в любом паспорте: (название, тип, обязательный)
const baseCriteria = [
  ('Наименование', 'Текст', true),
  ('Модель', 'Текст', true),
  ('Инвентарный номер', 'Текст', true),
  ('Цех', 'Список', true),
  ('Ответственный', 'Сотрудник', false),
];

DateTime daysAgo(int d) => DateTime.now().subtract(Duration(days: d));

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${two(d.day)}.${two(d.month)}.${d.year}';

String fmtShort(DateTime d) => '${two(d.day)}.${two(d.month)}.${two(d.year % 100)}';

String fmtHours(double h) => h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);

/// Простой для показа: «45 мин», «2 ч», «1 ч 30 мин»
String fmtDowntime(double h) {
  final total = (h * 60).round();
  if (total == 0) return '0 ч';
  final hours = total ~/ 60;
  final minutes = total % 60;
  if (hours == 0) return '$minutes мин';
  return minutes == 0 ? '$hours ч' : '$hours ч $minutes мин';
}

/// Часы для выгрузки в Excel: «0,42» — точности хватает, чтобы не терять минуты
String csvHours(double h) => h.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

/// Количество на складе: до трёх знаков, без лишних нулей, с запятой
String fmtQty(double v) {
  final s = v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  return (s == '-0' ? '0' : s).replaceAll('.', ',');
}

/// Число из поля ввода или файла: «1 234,50» → 1234.5; не число — null
double? parseNum(String s) =>
    double.tryParse(s.replaceAll(RegExp(r'[\s ]'), '').replaceAll(',', '.'));

/// «1 позиция», «2 позиции», «5 позиций»
String plural(int n, String one, String few, String many) {
  final d = n % 100;
  if (d >= 11 && d <= 14) return many;
  return switch (n % 10) { 1 => one, 2 || 3 || 4 => few, _ => many };
}

