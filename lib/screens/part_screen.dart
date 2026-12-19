part of '../main.dart';

// ============================================================
// КАРТОЧКА ПОЗИЦИИ СКЛАДА: остаток, действия, станки, история движений
// ============================================================

/// Запрос к базе по складу, который повторяется после каждого обновления склада
class StockQuery<T> extends StatefulWidget {
  final Future<T> Function() query;
  final Widget Function(BuildContext context, T? data, bool failed) builder;

  const StockQuery({super.key, required this.query, required this.builder});

  @override
  State<StockQuery<T>> createState() => _StockQueryState<T>();
}

class _StockQueryState<T> extends State<StockQuery<T>> {
  int _revision = -1;
  Future<T>? _future;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (_revision != store.stockRevision) {
          _revision = store.stockRevision;
          _future = widget.query();
        }
        return FutureBuilder<T>(
          future: _future,
          builder: (context, snap) => widget.builder(context, snap.data, snap.hasError),
        );
      },
    );
  }
}

class PartScreen extends StatelessWidget {
  final String partId;

  const PartScreen({super.key, required this.partId});

  void _move(BuildContext context, Part p, MovementType type) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => MovementScreen(type: type, part: p)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.tryPartById(partId);
        if (p == null) return const Scaffold(body: Center(child: Text('Позиция не найдена')));
        final low = store.isLow(p);
        final qty = store.qtyOf(p);
        final linked = [for (final id in store.equipmentIdsFor(p)) ?store.tryById(id)]
          ..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                DetailTopBar(
                  caption: 'Позиция склада',
                  trailing: auth.isAdmin
                      ? SquareIconButton(
                          icon: Icons.edit_outlined,
                          tooltip: 'Редактировать',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => PartFormScreen(part: p)),
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name, style: cond(27)),
                            if (low) ...[
                              const SizedBox(height: 6),
                              Text('Заканчивается', style: body(13)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Tooltip(
                        message: 'QR-код позиции — нажмите, чтобы распечатать',
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => PartQrScreen(part: p)),
                          ),
                          child: Container(
                            width: 76,
                            height: 76,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.line)),
                            child: QrImageView(data: partQrData(p), padding: EdgeInsets.zero),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                DashedBox(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ОСТАТОК', style: caps()),
                            const SizedBox(height: 2),
                            Text('${fmtQty(qty)} ${p.unit}', style: cond(30)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(fmtMoney(store.valueOf(p)), style: cond(22)),
                          Text('стоимость по партиям', style: body(12, color: C.muted)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      height: 44,
                      child: OrangeButton(
                        label: 'Выдать на ремонт',
                        icon: MovementType.issue.icon,
                        onPressed: () => _move(context, p, MovementType.issue),
                      ),
                    ),
                    if (auth.isAdmin)
                      ToolButton(
                        label: 'Приход',
                        icon: MovementType.receipt.icon,
                        onPressed: () => _move(context, p, MovementType.receipt),
                      ),
                    ToolButton(
                      label: 'Вернуть',
                      icon: MovementType.returned.icon,
                      onPressed: () => _move(context, p, MovementType.returned),
                    ),
                    ToolButton(
                      label: 'Списать брак',
                      icon: MovementType.writeoff.icon,
                      onPressed: () => _move(context, p, MovementType.writeoff),
                    ),
                    if (auth.isAdmin)
                      ToolButton(
                        label: 'Корректировка',
                        icon: MovementType.adjust.icon,
                        onPressed: () => _move(context, p, MovementType.adjust),
                      ),
                  ],
                ),
                const SectionTitle('Сведения'),
                InfoTable(rows: [
                  ('Артикул', p.article),
                  ('Категория', p.category),
                  ('Место', p.location),
                  ('Единица', p.unit),
                  ('Минимум', p.minQty > 0 ? '${fmtQty(p.minQty)} ${p.unit}' : 'не задан'),
                  ('Цена прихода', p.lastPrice > 0 ? fmtMoney(p.lastPrice) : ''),
                ]),
                if (p.photoPath.isNotEmpty) ...[
                  const SectionTitle('Фото'),
                  Align(alignment: Alignment.centerLeft, child: StoredImage(path: p.photoPath, size: 120)),
                ],
                const SectionTitle('Подходящие станки'),
                if (linked.isEmpty)
                  Text(
                    auth.isAdmin
                        ? 'Не указаны — выберите станки в редактировании позиции.'
                        : 'Не указаны.',
                    style: body(14, color: C.muted),
                  )
                else
                  WhiteBox(
                    child: Column(
                      children: [
                        for (final e in linked)
                          InkWell(
                            hoverColor: C.hover,
                            onTap: () => openPassport(context, e),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                              child: Row(
                                children: [
                                  Expanded(child: Text(e.title, style: cond(16))),
                                  Text(e.inventoryNumber, style: mono(14, color: C.muted)),
                                  const Icon(Icons.chevron_right, color: C.muted),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SectionTitle('История движений'),
                StockQuery<List<StockMovement>>(
                  query: () => store.movementsForPart(partId),
                  builder: (context, list, failed) {
                    if (failed) return Text('Не удалось загрузить историю', style: body(14, color: C.red));
                    if (list == null) {
                      return Center(child: CircularProgressIndicator(color: C.orange));
                    }
                    if (list.isEmpty) return Text('Движений пока не было', style: body(14, color: C.muted));
                    return WhiteBox(
                      child: Column(children: [for (final m in list) MovementRow(movement: m, unit: p.unit)]),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Строка истории: вид движения, количество со знаком, кто, когда, станок, сумма, причина, фото
class MovementRow extends StatelessWidget {
  final StockMovement movement;
  final String unit;

  const MovementRow({super.key, required this.movement, required this.unit});

  @override
  Widget build(BuildContext context) {
    final m = movement;
    final at = m.createdAt;
    final eq = m.equipmentId == null ? null : store.tryById(m.equipmentId!);
    final record = m.recordId == null ? null : store.records.where((r) => r.id == m.recordId).firstOrNull;
    final meta = [
      '${fmtDate(at)} ${two(at.hour)}:${two(at.minute)}',
      m.author,
      if (eq != null) eq.title,
      if (m.supplier.isNotEmpty) m.supplier,
      if (m.docNo.isNotEmpty) 'накл. ${m.docNo}',
    ].where((s) => s.isNotEmpty).join(' · ');

    return InkWell(
      hoverColor: C.hover,
      onTap: record == null
          ? null
          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => RecordScreen(record: record))),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(m.type.icon, size: 20, color: m.type.color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.type.label, style: body(15)),
                  Text(meta, style: body(13, color: C.muted)),
                  if (m.reason.isNotEmpty) Text(m.reason, style: body(13)),
                  if (m.photos.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final path in m.photos) StoredImage(path: path, size: 52, gallery: m.photos)],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${m.qty > 0 ? '+' : '−'}${fmtQty(m.qty.abs())} $unit',
                  style: mono(15, color: m.qty > 0 ? C.green : C.ink),
                ),
                if (m.amount > 0) Text(fmtMoney(m.amount), style: mono(13, color: C.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
