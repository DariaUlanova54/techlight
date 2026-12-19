part of '../main.dart';

// ============================================================
// ПАСПОРТ СТАНКА: вкладки Паспорт / История / Документы / Запчасти
// ============================================================

class PassportScreen extends StatelessWidget {
  final String equipmentId;

  const PassportScreen({super.key, required this.equipmentId});

  void _addRecord(BuildContext context, Equipment e, WorkType type) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddRecordScreen(equipment: e, initialType: type)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final e = store.tryById(equipmentId);
        if (e == null) return const Scaffold(body: SizedBox()); // только что удалили

        return DefaultTabController(
          length: 4,
          child: Scaffold(
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DetailTopBar(
                          caption: 'Паспорт оборудования № ${e.inventoryNumber}',
                          trailing: auth.isAdmin
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SquareIconButton(
                                      icon: Icons.edit_outlined,
                                      tooltip: 'Редактировать',
                                      onPressed: () => editEquipment(context, e),
                                    ),
                                    const SizedBox(width: 8),
                                    SquareIconButton(
                                      icon: Icons.delete_outline,
                                      tooltip: 'Удалить',
                                      onPressed: () => deleteEquipmentWithConfirm(context, e, closePassport: true),
                                    ),
                                  ],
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
                                    Text(e.title, style: cond(27)),
                                    const SizedBox(height: 6),
                                    if (auth.isAdmin)
                                      Tooltip(
                                        message: 'Изменить статус',
                                        child: InkWell(
                                          borderRadius: BorderRadius.zero,
                                          onTap: () => changeEquipmentState(context, e),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(statusInfo(e).$1, style: body(13)),
                                              const SizedBox(width: 6),
                                              const Icon(Icons.edit_outlined, size: 16, color: C.muted),
                                            ],
                                          ),
                                        ),
                                      )
                                    else
                                      Text(statusInfo(e).$1, style: body(13)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Tooltip(
                                message: 'QR-код станка — нажмите, чтобы распечатать',
                                child: InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => QrScreen(equipment: e)),
                                  ),
                                  child: Container(
                                    width: 76,
                                    height: 76,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.line)),
                                    child: QrImageView(data: qrData(e), padding: EdgeInsets.zero),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TabBar(
                      // на телефоне четыре вкладки не помещаются — полоса прокручивается, слова не обрезаются
                      isScrollable: isNarrow(context),
                      tabAlignment: isNarrow(context) ? TabAlignment.start : null,
                      labelColor: C.ink,
                      unselectedLabelColor: C.muted,
                      // на телефоне шрифт меньше и отступы уже, чтобы слова влезали целиком
                      labelPadding: EdgeInsets.symmetric(horizontal: isNarrow(context) ? 10 : 16),
                      labelStyle: caps(size: isNarrow(context) ? 13 : 16, color: C.ink),
                      unselectedLabelStyle: caps(size: isNarrow(context) ? 13 : 16),
                      indicator: UnderlineTabIndicator(borderSide: BorderSide(color: C.orange, width: 3)),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: C.ink,
                      tabs: const [
                        Tab(text: 'ПАСПОРТ'),
                        Tab(text: 'ИСТОРИЯ'),
                        Tab(text: 'ДОКУМЕНТЫ'),
                        Tab(text: 'ЗАПЧАСТИ'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        PassportTab(equipment: e),
                        HistoryTab(equipment: e),
                        DocumentsTab(equipment: e),
                        PartsTab(equipment: e),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: C.bg,
                  border: Border(top: BorderSide(color: C.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          foregroundColor: C.red,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: C.red),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                        ),
                        onPressed: () => _addRecord(context, e, WorkType.breakdown),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Поломка', maxLines: 1, style: cond(17, color: C.red)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 52,
                        child: OrangeButton(
                          label: 'Внести запись',
                          icon: Icons.add,
                          onPressed: () => _addRecord(context, e, WorkType.maintenance),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class PassportTab extends StatelessWidget {
  final Equipment equipment;

  const PassportTab({super.key, required this.equipment});

  @override
  Widget build(BuildContext context) {
    final e = equipment;
    final next = store.nextService(e);
    final days = store.daysToService(e);
    final overdue = days != null && days < 0;
    final template = store.templateById(e.templateId);

    final rows = <(String, String)>[
      ('Инв. номер', e.inventoryNumber),
      ('Тип', template.title),
      ('Модель', e.model),
      ('Изготовитель', e.manufacturer),
      ('Заводской №', e.serialNumber),
      ('Год выпуска', e.year?.toString() ?? ''),
      ('Размещение', [e.workshop, e.location].where((s) => s.isNotEmpty).join(', ')),
      ('Ответственный', e.responsible),
      ('Периодичность ТО', serviceIntervals[e.intervalDays] ?? 'Раз в ${e.intervalDays} дн.'),
      for (final c in template.criteria) (c.label, e.values[c.name] ?? ''),
    ];


    final serviceCard = DashedBox(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('СЛЕДУЮЩЕЕ ПЛАНОВОЕ ТО', style: caps()),
                const SizedBox(height: 2),
                Text(next == null ? 'Не назначено' : fmtDate(next), style: cond(30)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(days == null ? '—' : '${days.abs()}', style: cond(32)),
              Text(
                days == null ? 'ТО не проводилось' : (overdue ? 'дней просрочено' : 'дней осталось'),
                style: body(12, color: C.muted),
              ),
            ],
          ),
        ],
      ),
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Общие сведения', style: cond(20))),
            if (auth.isAdmin)
              TextButton.icon(
                onPressed: () => editEquipment(context, e),
                icon: Icon(Icons.edit_outlined, size: 18, color: C.orange),
                label: Text('Редактировать', style: cond(15, color: C.orange)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        InfoTable(rows: rows),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        serviceCard,
        const SizedBox(height: 18),
        info,
      ],
    );
  }
}

class HistoryTab extends StatefulWidget {
  final Equipment equipment;

  const HistoryTab({super.key, required this.equipment});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  WorkType? _filter; // null = все записи

  @override
  Widget build(BuildContext context) {
    final all = store.recordsFor(widget.equipment.id);
    final yearAgo = DateTime.now().subtract(const Duration(days: 365));
    final lastYear = all.where((r) => r.date.isAfter(yearAgo)).toList();
    final downtime = lastYear.fold<double>(0, (s, r) => s + r.downtimeHours);
    final repairs = lastYear.where((r) => r.type == WorkType.repair).length;
    final shown = _filter == null ? all : all.where((r) => r.type == _filter).toList();

    const filters = <(WorkType?, String)>[
      (null, 'Все'),
      (WorkType.maintenance, 'ТО'),
      (WorkType.repair, 'Ремонты'),
      (WorkType.breakdown, 'Поломки'),
      (WorkType.inspection, 'Осмотры'),
    ];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        WhiteBox(
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatCell(value: '${lastYear.length}', label: 'записей за год'),
                const VerticalDivider(width: 1, color: C.lineSoft),
                StatCell(value: fmtDowntime(downtime), label: 'простой за год', color: C.orange),
                const VerticalDivider(width: 1, color: C.lineSoft),
                StatCell(value: '$repairs', label: 'ремонтов'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (type, label) in filters)
              SelectChip(
                label: label,
                selected: _filter == type,
                onTap: () => setState(() => _filter = type),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          EmptyState(
            icon: Icons.history,
            title: all.isEmpty ? 'Записей пока нет' : 'Нет записей этого вида',
            text: all.isEmpty
                ? 'Внесите первую запись — плановое ТО, осмотр, ремонт или поломку.'
                : 'Выберите другой фильтр, чтобы увидеть остальные записи.',
          )
        else
          WhiteBox(
            child: Column(children: [const RecordHeader(), for (final r in shown) RecordRow(record: r)]),
          ),
      ],
    );
  }
}

class DocumentsTab extends StatefulWidget {
  final Equipment equipment;

  const DocumentsTab({super.key, required this.equipment});

  @override
  State<DocumentsTab> createState() => _DocumentsTabState();
}

class _DocumentsTabState extends State<DocumentsTab> {
  bool _uploading = false;

  Future<void> _upload() async {
    final file = await pickDocument(context);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      await store.addDocument(widget.equipment, file.$1, file.$2);
      if (mounted) showSoon(context, 'Файл «${file.$1}» загружен');
    } catch (e) {
      if (mounted) showSoon(context, 'Не удалось загрузить файл: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _delete(DocumentFile d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Удалить файл?', style: cond(22)),
        content: Text('«${d.name}» будет удалён без возможности восстановления.', style: body(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Удалить', style: cond(16, color: C.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await store.deleteDocument(d);
    } catch (e) {
      if (mounted) showSoon(context, 'Не удалось удалить: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final docs = widget.equipment.documents;
    final photos = [for (final d in docs) if (d.isImage && d.path.isNotEmpty) d.path];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        InkWell(
          onTap: _uploading ? null : _upload,
          child: DashedBox(
            color: C.line,
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                if (_uploading)
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: C.orange),
                  )
                else
                  Icon(Icons.upload_outlined, color: C.orange, size: 28),
                const SizedBox(height: 6),
                Text(_uploading ? 'Загружаю…' : 'Загрузить документ или фото', style: cond(17)),
                const SizedBox(height: 2),
                Text('PDF, JPG, PNG, Word, Excel · до 20 МБ', style: body(12, color: C.muted)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: Text('Файлы станка', style: cond(20))),
            Text('${docs.length} шт.', style: cond(15, color: C.muted)),
          ],
        ),
        const SizedBox(height: 8),
        if (docs.isEmpty)
          Text('Документов пока нет — загрузите паспорт завода-изготовителя, инструкции, схемы.',
              style: body(14, color: C.muted))
        else
          WhiteBox(
            child: Column(
              children: [
                for (final d in docs)
                  InkWell(
                    hoverColor: C.hover,
                    onTap: d.path.isEmpty
                        ? () => showSoon(context, 'Файл не загружен в хранилище')
                        : d.isImage
                            ? () => showPhotoViewer(context, photos, photos.indexOf(d.path))
                            : () => openStoredFile(context, d.path),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                      child: Row(
                        children: [
                          if (d.isImage && d.path.isNotEmpty)
                            StoredImage(path: d.path, size: 52, gallery: photos)
                          else
                            Container(
                              width: 44,
                              height: 52,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: Border.all(color: d.ext == 'PDF' ? C.red : C.orange),
                              ),
                              child: Text(d.ext, style: cond(12, color: d.ext == 'PDF' ? C.red : C.orange)),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(d.name, style: body(15)),
                                const SizedBox(height: 2),
                                Text(d.meta, style: body(12, color: C.muted)),
                              ],
                            ),
                          ),
                          Icon(d.isImage ? Icons.zoom_in : Icons.open_in_new, color: C.orange),
                          if (auth.isAdmin)
                            IconButton(
                              tooltip: 'Удалить',
                              icon: const Icon(Icons.delete_outline, color: C.muted),
                              onPressed: () => _delete(d),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Вкладка «Запчасти»: подходящие позиции с остатками и что тратили на этот станок за год
class PartsTab extends StatelessWidget {
  final Equipment equipment;

  const PartsTab({super.key, required this.equipment});

  @override
  Widget build(BuildContext context) {
    if (!store.warehouseReady) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'Склад не подключён',
        text: 'Администратору нужно выполнить файл supabase/warehouse.sql в Supabase.',
      );
    }
    final fit = store.partsForEquipment(equipment.id);
    final spend = partSpend(days: 365, equipmentId: equipment.id);
    final total = spend.fold<double>(0, (s, x) => s + x.$3);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DashedBox(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ПОТРАЧЕНО ЗА ГОД', style: caps()),
              const SizedBox(height: 2),
              Text(fmtMoney(total), style: cond(30, color: C.orange)),
              Text('запчасти со склада с учётом возвратов', style: body(12, color: C.muted)),
            ],
          ),
        ),
        const SectionTitle('Подходящие позиции'),
        if (fit.isEmpty)
          Text(
            auth.isAdmin
                ? 'Не указаны. Выберите этот станок в карточке позиции на складе.'
                : 'Не указаны.',
            style: body(14, color: C.muted),
          )
        else
          WhiteBox(child: Column(children: [for (final p in fit) PartRow(part: p)])),
        const SectionTitle('Что тратили за год'),
        if (spend.isEmpty)
          Text('Со склада на этот станок ещё ничего не списывали.', style: body(14, color: C.muted))
        else
          WhiteBox(
            child: Column(
              children: [
                for (final (p, qty, amount) in spend)
                  InkWell(
                    hoverColor: C.hover,
                    onTap: () => openPart(context, p),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                      child: Row(
                        children: [
                          Expanded(child: Text(p.name, style: cond(16))),
                          Text('${fmtQty(qty)} ${p.unit}', style: mono(14)),
                          const SizedBox(width: 12),
                          Text(fmtMoney(amount), style: mono(14, color: C.muted)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Окно «Изменить статус»: работает / в ремонте / законсервирован
Future<void> changeEquipmentState(BuildContext context, Equipment e) async {
  const options = [
    (EquipmentState.working, 'Работает', 'Станок в работе. Если срок ТО прошёл, статус покажет «ТО просрочено».'),
    (EquipmentState.repair, 'В ремонте', 'Станок остановлен на ремонт.'),
    (EquipmentState.stopped, 'Законсервирован', 'Выведен из работы: напоминания о ТО не приходят.'),
  ];
  final picked = await showDialog<EquipmentState>(
    context: context,
    builder: (ctx) => SimpleDialog(
      backgroundColor: Colors.white,
      title: Text('Статус: ${e.title}', style: cond(20)),
      children: [
        for (final (state, label, hint) in options)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, state),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: body(16)),
                      Text(hint, style: body(13, color: C.muted)),
                    ],
                  ),
                ),
                if (e.state == state) Icon(Icons.check, color: C.orange),
              ],
            ),
          ),
      ],
    ),
  );
  if (picked == null || picked == e.state) return;
  store.setEquipmentState(e, picked);
  if (context.mounted) showSoon(context, 'Статус изменён: ${picked.label}');
}
