part of '../main.dart';

// ============================================================
// ЭКРАН ОДНОЙ ЗАПИСИ ЖУРНАЛА
// ============================================================

class RecordScreen extends StatelessWidget {
  final MaintenanceRecord record;

  const RecordScreen({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    // запись берём из хранилища заново — после исправления экран сразу показывает новую версию
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final fresh = record.id == null ? null : store.records.where((x) => x.id == record.id).firstOrNull;
        return _build(context, fresh ?? record);
      },
    );
  }

  Widget _build(BuildContext context, MaintenanceRecord r) {
    final e = store.tryById(r.equipmentId);
    if (e == null) {
      return const Scaffold(body: Center(child: Text('Оборудование удалено')));
    }

    final header = Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(r.type.icon, size: 30, color: r.type.color),
          const SizedBox(width: 10),
          Expanded(child: Text(r.type.label, style: cond(30, color: r.type.color))),
          Text(fmtDate(r.date), style: cond(18, color: C.muted)),
        ],
      ),
    );

    final edited = r.editedAt == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const Icon(Icons.history, size: 16, color: C.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Исправлено ${fmtDate(r.editedAt!)} в ${two(r.editedAt!.hour)}:${two(r.editedAt!.minute)}'
                    '${r.editedBy.isEmpty ? '' : ' · ${r.editedBy}'}',
                    style: body(13, color: C.muted),
                  ),
                ),
              ],
            ),
          );

    Widget textBox(String text, {bool muted = false}) => WhiteBox(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            child: Text(text, style: body(16, color: muted ? C.muted : C.ink)),
          ),
        );

    final main = <Widget>[
      const SectionTitle('Что сделано'),
      textBox(r.description.isEmpty ? '—' : r.description),
      const SectionTitle('Комментарий'),
      textBox(r.comment.isEmpty ? 'Без комментария' : r.comment, muted: r.comment.isEmpty),
      const SectionTitle('Фото'),
      if (r.photos.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final p in r.photos) StoredImage(path: p, size: 120, gallery: r.photos)],
        )
      else
      DashedBox(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.photo_camera_outlined, color: C.orange),
              const SizedBox(width: 8),
              Text('Фото не прикреплены', style: body(14, color: C.muted)),
            ],
          ),
        ),
      ),
    ];

    final side = <Widget>[
      const SectionTitle('Оборудование'),
      WhiteBox(
        child: InkWell(
          hoverColor: C.hover,
          onTap: () => openPassport(context, e),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                EquipmentIcon(equipment: e),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title, style: cond(18)),
                      const SizedBox(height: 2),
                      Text('${e.inventoryNumber} · ${e.workshop}', style: body(13, color: C.muted)),
                    ],
                  ),
                ),
                Text('Паспорт', style: cond(14, color: C.orange)),
                Icon(Icons.chevron_right, color: C.orange),
              ],
            ),
          ),
        ),
      ),
      const SectionTitle('Детали'),
      InfoTable(rows: [
        ('Дата', fmtDate(r.date)),
        ('Вид работ', r.type.label),
        ('Узел', r.unit.isEmpty ? '—' : r.unit),
        ('Запчасти', r.parts.isEmpty ? '—' : r.parts),
        ('Стоимость запчастей', r.partsCost > 0 ? fmtMoney(r.partsCost) : '—'),
        ('Простой', r.downtimeHours > 0 ? fmtDowntime(r.downtimeHours) : 'нет'),
        ('Исполнитель', r.master),
      ]),
      RecordStockBlock(record: r),
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            DetailTopBar(
              caption: 'Запись журнала · ${e.inventoryNumber}',
              trailing: store.canEditRecord(r)
                  ? SizedBox(
                      height: 44,
                      child: OrangeButton(
                        label: 'Исправить',
                        icon: Icons.edit_outlined,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => AddRecordScreen(equipment: e, record: r)),
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            header,
            ?edited,
            if (store.isPending(r)) const PendingLabel(),
            const SizedBox(height: 4),
            ...main.take(2), // что сделано
            ...side.skip(2), // детали
            ...main.skip(2).take(2), // комментарий
            ...side.take(2), // оборудование
            ...main.skip(4), // фото
            if (r.editedAt != null && r.id != null) RecordHistory(record: r),
          ],
        ),
      ),
    );
  }
}

/// Что списано со склада по записи (с учётом возвратов).
/// embedded — внутри формы исправления: только список, без заголовка и кнопок возврата.
class RecordStockBlock extends StatelessWidget {
  final MaintenanceRecord record;
  final bool embedded;

  const RecordStockBlock({super.key, required this.record, this.embedded = false});

  Future<void> _return(BuildContext context, Part part, double issued) async {
    final ctrl = TextEditingController(text: fmtQty(issued));
    final qty = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Вернуть на склад', style: cond(22)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: part.name, suffixText: part.unit),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, parseNum(ctrl.text)),
            child: Text('Вернуть', style: cond(16, color: C.orange)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (qty == null || qty <= 0 || !context.mounted) return;
    try {
      final r = record;
      final m = await store.applyMovement(
        part,
        MovementType.returned,
        qty,
        equipmentId: r.equipmentId,
        recordId: r.id,
      );
      // стоимость запчастей в записи уменьшается; прежнее значение останется в истории исправлений
      store.updateRecord(
        r,
        MaintenanceRecord(
          equipmentId: r.equipmentId,
          date: r.date,
          type: r.type,
          unit: r.unit,
          description: r.description,
          parts: r.parts,
          master: r.master,
          downtimeHours: r.downtimeHours,
          comment: r.comment,
          partsCost: max(0, r.partsCost - m.amount),
          photos: r.photos,
          createdBy: r.createdBy,
        ),
      );
      if (context.mounted) showSoon(context, 'Возврат записан: ${part.name}');
    } catch (e) {
      if (context.mounted) showSoon(context, stockErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = record.id;
    if (id == null || !store.warehouseReady) return const SizedBox.shrink();
    return StockQuery<List<StockMovement>>(
      key: ValueKey(id),
      query: () => store.movementsForRecord(id),
      builder: (context, list, failed) {
        final issued = <String, double>{};
        final amounts = <String, double>{};
        for (final m in list ?? const <StockMovement>[]) {
          if (m.type != MovementType.issue && m.type != MovementType.returned) continue;
          final sign = m.type == MovementType.issue ? 1 : -1;
          issued[m.partId] = (issued[m.partId] ?? 0) - m.qty;
          amounts[m.partId] = (amounts[m.partId] ?? 0) + sign * m.amount;
        }
        final rows = issued.entries.where((x) => x.value > 0 && store.tryPartById(x.key) != null).toList();
        if (rows.isEmpty) return const SizedBox.shrink();
        final canReturn = !embedded && store.canEditRecord(record);

        final items = [
          for (final x in rows)
            Container(
              padding: EdgeInsets.symmetric(horizontal: embedded ? 0 : 12, vertical: embedded ? 4 : 10),
              decoration: embedded
                  ? null
                  : const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: embedded ? null : () => openPart(context, store.tryPartById(x.key)!),
                      child: Text(store.tryPartById(x.key)!.name, style: body(14)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('${fmtQty(x.value)} ${store.tryPartById(x.key)!.unit}', style: mono(14)),
                  if ((amounts[x.key] ?? 0) > 0) ...[
                    const SizedBox(width: 10),
                    Text(fmtMoney(amounts[x.key]!), style: mono(13, color: C.muted)),
                  ],
                  if (canReturn)
                    IconButton(
                      tooltip: 'Вернуть на склад',
                      icon: Icon(MovementType.returned.icon, size: 20, color: C.orange),
                      onPressed: () => _return(context, store.tryPartById(x.key)!, x.value),
                    ),
                ],
              ),
            ),
        ];

        if (embedded) {
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Уже выдано (вернуть можно на экране записи):', style: body(12, color: C.muted)),
                ...items,
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Запчасти со склада'),
            WhiteBox(child: Column(children: items)),
          ],
        );
      },
    );
  }
}

/// История исправлений записи: что и на что поменяли, кто и когда
class RecordHistory extends StatelessWidget {
  final MaintenanceRecord record;

  const RecordHistory({super.key, required this.record});

  static const _fields = [
    ('date', 'Дата'),
    ('type', 'Вид работ'),
    ('unit', 'Узел'),
    ('description', 'Что сделано'),
    ('parts', 'Запчасти'),
    ('parts_cost', 'Стоимость, ₽'),
    ('downtime_hours', 'Простой'),
    ('comment', 'Комментарий'),
    ('photos', 'Фото'),
  ];

  /// Текущая версия записи в том же виде, что строки истории
  Map<String, dynamic> _current() => {
        'date': sqlDate(record.date),
        'type': record.type.name,
        'unit': record.unit,
        'description': record.description,
        'parts': record.parts,
        'parts_cost': record.partsCost,
        'downtime_hours': record.downtimeHours,
        'comment': record.comment,
        'photos': record.photos,
      };

  String _show(String key, Object? v) {
    if (v == null || (v is String && v.isEmpty)) return '—';
    return switch (key) {
      'type' => workTypeFrom(v.toString()).label,
      'date' => fmtDate(DateTime.parse(v.toString())),
      'photos' => '${(v as List).length} шт.',
      'parts_cost' => fmtHours((v as num).toDouble()),
      'downtime_hours' => fmtDowntime((v as num).toDouble()),
      _ => v.toString(),
    };
  }

  bool _same(String key, Object? a, Object? b) {
    if (key == 'photos') return (a as List? ?? []).join('|') == (b as List? ?? []).join('|');
    if (key == 'parts_cost' || key == 'downtime_hours') {
      return ((a as num?) ?? 0).toDouble() == ((b as num?) ?? 0).toDouble();
    }
    if (key == 'date') return '${a ?? ''}'.padRight(10).substring(0, 10) == '${b ?? ''}'.padRight(10).substring(0, 10);
    return (a ?? '').toString() == (b ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: store.recordEdits(record.id!),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('История изменений недоступна: выполните supabase/record_edits.sql',
                style: body(13, color: C.muted)),
          );
        }
        final edits = snap.data ?? [];
        if (edits.isEmpty) return const SizedBox.shrink();
        final items = <Widget>[];
        for (var i = 0; i < edits.length; i++) {
          final before = (edits[i]['old_data'] as Map).cast<String, dynamic>();
          final after = i == 0 ? _current() : (edits[i - 1]['old_data'] as Map).cast<String, dynamic>();
          final at = DateTime.parse(edits[i]['edited_at']).toLocal();
          final who = (edits[i]['edited_by'] ?? '').toString();
          final changes = [
            for (final (key, label) in _fields)
              if (!_same(key, before[key], after[key])) (label, _show(key, before[key]), _show(key, after[key])),
          ];
          items.add(Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${fmtDate(at)} ${two(at.hour)}:${two(at.minute)}${who.isEmpty ? '' : ' · $who'}',
                    style: body(13)),
                const SizedBox(height: 4),
                if (changes.isEmpty)
                  Text('Без изменений в полях', style: body(13, color: C.muted))
                else
                  for (final (label, was, now) in changes)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text.rich(TextSpan(style: body(13), children: [
                        TextSpan(text: '$label: ', style: body(13, color: C.muted)),
                        TextSpan(
                          text: was,
                          style: body(13, color: C.muted).copyWith(decoration: TextDecoration.lineThrough),
                        ),
                        const TextSpan(text: '  →  '),
                        TextSpan(text: now, style: body(13)),
                      ])),
                    ),
              ],
            ),
          ));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('История изменений'),
            WhiteBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)),
          ],
        );
      },
    );
  }
}
