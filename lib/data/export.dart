part of '../main.dart';

// ============================================================
// ЭКСПОРТ В CSV (открывается в Excel)
// ============================================================

String _csvCell(Object? v) {
  final s = (v ?? '').toString();
  if (s.contains(';') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
  return s;
}

/// CSV с разделителем «;» и BOM — так Excel сразу правильно показывает кириллицу
Uint8List buildCsv(List<List<Object?>> rows) {
  final text = rows.map((r) => r.map(_csvCell).join(';')).join('\r\n');
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);
}

String fmtMoney(double v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b ₽';
}

/// Спрашивает, куда сохранить файл, и сохраняет его
Future<void> saveCsv(BuildContext context, String name, List<List<Object?>> rows) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final path = await FileSaver.instance.saveAs(
      name: name,
      bytes: buildCsv(rows),
      fileExtension: 'csv',
      mimeType: MimeType.csv,
    );
    if (path != null) messenger.showSnackBar(SnackBar(content: Text('Файл сохранён: $path')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Не удалось сохранить файл: $e')));
  }
}

String get _stamp => sqlDate(DateTime.now());

/// «Нужно заказать»: список для снабжения
Future<void> exportOrderList(BuildContext context, List<Part> list) => saveCsv(
      context,
      'Нужно_заказать_$_stamp',
      [
        ['Наименование', 'Артикул', 'Ед.', 'Остаток', 'Минимум', 'До минимума', 'Цена прихода, ₽', 'Место'],
        for (final p in list)
          [
            p.name,
            p.article,
            p.unit,
            fmtQty(store.qtyOf(p)),
            fmtQty(p.minQty),
            fmtQty(max(0, p.minQty - store.qtyOf(p))),
            p.lastPrice > 0 ? p.lastPrice.toStringAsFixed(2).replaceAll('.', ',') : '',
            p.location,
          ],
      ],
    );

/// Экспорт журнала (с учётом текущих фильтров)
Future<void> exportJournal(BuildContext context, List<MaintenanceRecord> list) => saveCsv(
      context,
      'Журнал_ТО_$_stamp',
      [
        ['Дата', 'Инв. №', 'Оборудование', 'Вид работ', 'Узел', 'Что сделано', 'Запчасти', 'Стоимость запчастей, ₽',
            'Простой, ч', 'Исполнитель', 'Комментарий'],
        for (final r in list)
          [
            fmtDate(r.date),
            store.tryById(r.equipmentId)?.inventoryNumber,
            store.tryById(r.equipmentId)?.title,
            r.type.label,
            r.unit,
            r.description,
            r.parts,
            r.partsCost > 0 ? r.partsCost.toStringAsFixed(2).replaceAll('.', ',') : '',
            csvHours(r.downtimeHours),
            r.master,
            r.comment,
          ],
      ],
    );
