part of '../main.dart';

// ============================================================
// СПИСОК ОБОРУДОВАНИЯ
// ============================================================

/// Фильтр по дате следующего ТО
enum DueFilter { all, overdue, week, month, none }

/// По какому столбцу сортируем
enum SortBy { inventory, next }

class EquipmentListPage extends StatefulWidget {
  const EquipmentListPage({super.key});

  @override
  State<EquipmentListPage> createState() => _EquipmentListPageState();
}

class _EquipmentListPageState extends State<EquipmentListPage> {
  String _query = '';
  DisplayStatus? _status; // null = все
  String? _templateId; // null = все типы
  DueFilter _due = DueFilter.all;
  SortBy _sort = SortBy.inventory;
  bool _asc = true;

  bool get _filtered => _query.isNotEmpty || _status != null || _templateId != null || _due != DueFilter.all;

  void _resetFilters() => setState(() {
        _query = '';
        _search.clear();
        _status = null;
        _templateId = null;
        _due = DueFilter.all;
      });

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openAdd() => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddPassportScreen()));
  void _openImport() => Navigator.push(context, MaterialPageRoute(builder: (_) => const EquipmentImportScreen()));

  void _sortBy(SortBy s) => setState(() {
        if (_sort == s) {
          _asc = !_asc;
        } else {
          _sort = s;
          _asc = true;
        }
      });

  bool _matchesDue(Equipment e) {
    final days = e.state != EquipmentState.working ? null : store.daysToService(e);
    return switch (_due) {
      DueFilter.all => true,
      DueFilter.overdue => days != null && days < 0,
      DueFilter.week => days != null && days >= 0 && days <= 7,
      DueFilter.month => days != null && days >= 0 && days <= 30,
      DueFilter.none => store.nextService(e) == null,
    };
  }

  int _compare(Equipment a, Equipment b) {
    final r = switch (_sort) {
      SortBy.inventory => a.inventoryNumber.compareTo(b.inventoryNumber),
      SortBy.next => _compareDates(store.nextService(a), store.nextService(b)),
    };
    return _asc ? r : -r;
  }

  /// Оборудование без даты ТО всегда в конце списка
  int _compareDates(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return _asc ? 1 : -1;
    if (b == null) return _asc ? -1 : 1;
    return a.compareTo(b);
  }

  static const _statusOptions = <(DisplayStatus?, String)>[
    (null, 'Все'),
    (DisplayStatus.ok, 'Работает'),
    (DisplayStatus.needService, 'ТО просрочено'),
    (DisplayStatus.repair, 'В ремонте'),
    (DisplayStatus.stopped, 'Законсервирован'),
  ];

  static const _dueOptions = <(DueFilter, String)>[
    (DueFilter.all, 'Любая дата'),
    (DueFilter.overdue, 'Просрочено'),
    (DueFilter.week, '7 дней'),
    (DueFilter.month, '30 дней'),
    (DueFilter.none, 'Не назначено'),
  ];

  /// Сколько фильтров выбрано (поиск не считаем — он виден в поле)
  int get _filterCount => [_status != null, _templateId != null, _due != DueFilter.all].where((b) => b).length;

  /// Одна кнопка «Фильтры» вместо трёх выпадающих списков
  Widget _filterButton() {
    final n = _filterCount;
    final active = n > 0;
    return OutlinedButton.icon(
      onPressed: _openFilters,
      style: OutlinedButton.styleFrom(
        backgroundColor: active ? C.ink : Colors.white,
        foregroundColor: active ? Colors.white : C.ink,
        side: BorderSide(color: active ? C.ink : C.line),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      icon: Icon(Icons.tune, size: 18, color: active ? Colors.white : C.orange),
      label: Text(active ? 'Фильтры · $n' : 'Фильтры', style: cond(15, color: active ? Colors.white : C.ink)),
    );
  }

  /// Кнопка «Фильтры» и плашка «Внимание» на одном уровне (на телефоне — друг под другом)
  Widget _filtersAndAlert(int overdue, int inRepair, {bool alertOnly = false}) {
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, // кнопка по высоте плашки «Внимание»
      children: [
        _filterButton(),
        if (_filterCount > 0) ...[
          const SizedBox(width: 6),
          TextButton.icon(
            onPressed: _resetFilters,
            icon: Icon(Icons.close, size: 16, color: C.orange),
            label: Text('Сбросить', style: cond(14, color: C.orange)),
          ),
        ],
      ],
    );
    if (overdue + inRepair == 0) {
      return Align(alignment: Alignment.centerLeft, child: SizedBox(height: 44, child: buttons));
    }

    final alert = DashedBox(
      color: C.orange,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: C.orangeDark, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: body(14, color: C.ink),
                children: [
                  const TextSpan(text: 'Внимание: '),
                  TextSpan(text: 'ТО просрочено — $overdue, в ремонте — $inRepair.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (alertOnly) return alert;
    if (isNarrow(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerLeft, child: SizedBox(height: 44, child: buttons)),
          const SizedBox(height: 10),
          alert,
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [buttons, const SizedBox(width: 12), Expanded(child: alert)],
      ),
    );
  }

  void _openFilters() {
    showModalBottomSheet(
      context: context,
      backgroundColor: C.bg,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          // Меняем и список, и само окно, чтобы выбор был виден сразу
          void update(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          Widget section<T>(String title, T value, List<(T, String)> options, ValueChanged<T> onChanged) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: caps(size: 12)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (v, text) in options)
                        ChoiceChip(
                          label: Text(text, style: body(14, color: v == value ? Colors.white : C.ink)),
                          selected: v == value,
                          showCheckmark: false,
                          selectedColor: C.ink,
                          backgroundColor: Colors.white,
                          side: BorderSide(color: v == value ? C.ink : C.line),
                          onSelected: (_) => update(() => onChanged(v)),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Фильтры', style: cond(24))),
                      if (_filterCount > 0)
                        TextButton(
                          onPressed: () => update(() {
                            _status = null;
                            _templateId = null;
                            _due = DueFilter.all;
                          }),
                          child: Text('Сбросить', style: cond(14, color: C.orange)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  section<DisplayStatus?>('Статус', _status, _statusOptions, (v) => _status = v),
                  section<String?>('Тип', _templateId, [
                    (null, 'Все'),
                    for (final t in store.templates) (t.id, t.title),
                  ], (v) => _templateId = v),
                  section<DueFilter>('Следующее ТО', _due, _dueOptions, (v) => _due = v),
                  SizedBox(
                    height: 48,
                    child: OrangeButton(label: 'Показать', icon: Icons.check, onPressed: () => Navigator.pop(sheet)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sortHeader(String text, SortBy s, {TextAlign align = TextAlign.left}) {
    final active = _sort == s;
    return InkWell(
      onTap: () => _sortBy(s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: align == TextAlign.right ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(child: Text(text, style: caps(size: 12, color: active ? C.ink : C.muted))),
          const SizedBox(width: 2),
          Icon(
            active ? (_asc ? Icons.arrow_upward : Icons.arrow_downward) : Icons.unfold_more,
            size: 14,
            color: active ? C.orange : C.muted,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final q = _query.toLowerCase();
        final items = store.equipment
            .where((e) => '${e.title} ${e.inventoryNumber} ${e.workshop}'.toLowerCase().contains(q))
            .where((e) => _status == null || store.status(e) == _status)
            .where((e) => _templateId == null || e.templateId == _templateId)
            .where(_matchesDue)
            .toList()
          ..sort(_compare);
        final overdue = store.equipment.where((e) => store.status(e) == DisplayStatus.needService).length;
        final inRepair = store.equipment.where((e) => store.status(e) == DisplayStatus.repair).length;
        final empty = store.equipment.isEmpty;
        final pcWide = pcWideTable(context);
        final stopped = store.equipment.where((e) => store.status(e) == DisplayStatus.stopped).length;
        final working = store.equipment.where((e) => store.status(e) == DisplayStatus.ok).length;
        final search = TextField(
          controller: _search,
          decoration: const InputDecoration(
            hintText: 'Название или инв. номер',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        );

        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'Оборудование',
              note: '${store.equipment.length} ед.',
              trailing: !auth.isAdmin
                  ? null
                  : isNarrow(context)
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SquareIconButton(icon: Icons.file_upload_outlined, tooltip: 'Импорт из Excel', onPressed: _openImport),
                            const SizedBox(width: 8),
                            SquareIconButton(icon: Icons.add, tooltip: 'Добавить оборудование', filled: true, onPressed: _openAdd),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ToolButton(label: 'Импорт', icon: Icons.file_upload_outlined, onPressed: _openImport),
                            const SizedBox(width: 8),
                            // печать QR-наклеек для всех станков, которые сейчас видны в списке
                            ToolButton(
                              label: 'Печать QR',
                              icon: Icons.qr_code_2,
                              onPressed: () => printQrLabels(context, items),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 38,
                              child: OrangeButton(label: 'Добавить оборудование', icon: Icons.add, onPressed: _openAdd),
                            ),
                          ],
                        ),
            ),
            if (empty)
              EmptyState(
                icon: Icons.precision_manufacturing_outlined,
                title: 'У вас ещё нет оборудования',
                text: auth.isAdmin
                    ? 'Добавьте первый станок, чтобы начать вести журнал ТО, ремонтов и поломок.'
                    : 'Оборудование пока не заведено. Попросите администратора добавить паспорта станков.',
                actionLabel: auth.isAdmin ? 'Добавить оборудование' : null,
                onAction: auth.isAdmin ? _openAdd : null,
              )
            else ...[
              const SizedBox(height: 14),
              if (pcWide) ...[
                pcKpiRow([
                  PcKpiCard(value: '$working', label: 'работает'),
                  PcKpiCard(value: '$overdue', label: 'ТО просрочено'),
                  PcKpiCard(value: '$inRepair', label: 'в ремонте'),
                  PcKpiCard(value: '$stopped', label: 'законсервирован'),
                ]),
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(width: 380, child: search),
                    const SizedBox(width: 10),
                    Expanded(child: _filtersAndAlert(overdue, inRepair)),
                  ],
                ),
              ] else ...[
                pcKpiRow([
                  PcKpiCard(value: '$working', label: 'работает'),
                  PcKpiCard(value: '$overdue', label: 'просрочено'),
                  PcKpiCard(value: '$inRepair', label: 'в ремонте'),
                ]),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: search),
                    // на ПК камеры нет: сканер открывать незачем, поиск находит станок по номеру
                    if (!isPcUi) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 44,
                        child: OrangeButton(
                          label: 'QR',
                          icon: Icons.qr_code_scanner,
                          color: C.graphite,
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ScanScreen()),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    SquareIconButton(icon: Icons.tune, tooltip: 'Фильтры', filled: _filterCount > 0, onPressed: _openFilters),
                  ],
                ),
                if (overdue + inRepair > 0) ...[
                  const SizedBox(height: 10),
                  _filtersAndAlert(overdue, inRepair, alertOnly: true),
                ],
              ],
              const SizedBox(height: 14),
              if (items.isEmpty)
                EmptyState(
                  icon: Icons.search_off,
                  title: 'Ничего не найдено',
                  text: 'Под выбранные условия не подходит ни одна единица оборудования.',
                  actionLabel: null,
                  onAction: null,
                ),
              if (items.isEmpty && _filtered)
                Center(
                  child: TextButton(
                    onPressed: _resetFilters,
                    child: Text('Сбросить поиск и фильтры', style: cond(15, color: C.orange)),
                  ),
                ),
              // таблица в белом блоке, как журнал
              if (items.isNotEmpty)
                WhiteBox(
                  child: Column(
                    children: [
                      Container(
                        padding: pcWide
                            ? const EdgeInsets.symmetric(horizontal: 14)
                            : EdgeInsets.fromLTRB(12, isNarrow(context) ? 10 : 0, 12, isNarrow(context) ? 8 : 0),
                        decoration: BoxDecoration(
                          color: pcWide ? C.tableHead : null,
                          border: const Border(bottom: BorderSide(color: C.line)),
                        ),
                        child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: pcWide ? 110 : (isNarrow(context) ? 78 : 84),
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: _sortHeader('ИНВ. №', SortBy.inventory),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                alignment: Alignment.centerLeft,
                                padding: EdgeInsets.symmetric(vertical: isNarrow(context) ? 0 : 10),
                                child: Text(
                                'НАИМЕНОВАНИЕ',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: caps(size: 12, color: C.muted),
                              ),
                              ),
                            ),
                            if (pcWide)
                              Container(
                                width: 160,
                                alignment: Alignment.centerLeft,
                                child: Text('ЦЕХ', style: caps(size: 12, color: C.muted)),
                              ),
                            if (!isNarrow(context))
                              Container(
                                width: 170,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 12),
                                decoration: pcWide ? null : const BoxDecoration(border: Border(left: BorderSide(color: C.line))),
                                child: Text('СТАТУС', style: caps(size: 12, color: C.muted)),
                              ),
                            if (isNarrow(context))
                              _sortHeader('СЛЕД. ТО', SortBy.next, align: TextAlign.right)
                            else ...[
                              Container(
                                width: 136,
                                alignment: Alignment.centerRight,
                                decoration: pcWide ? null : const BoxDecoration(border: Border(left: BorderSide(color: C.line))),
                                child: _sortHeader('СЛЕД. ТО', SortBy.next, align: TextAlign.right),
                              ),
                              if (auth.isAdmin) const SizedBox(width: 40),
                            ],
                          ],
                        ),
                        ),
                      ),
                      for (final e in items) EquipmentRow(equipment: e),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class EquipmentRow extends StatelessWidget {
  final Equipment equipment;

  const EquipmentRow({super.key, required this.equipment});

  @override
  Widget build(BuildContext context) {
    final e = equipment;
    final next = store.nextService(e);
    final showDate = next != null && e.state == EquipmentState.working;
    final narrow = isNarrow(context);
    final pcWide = pcWideTable(context);
    final dateText = Text(
      showDate ? fmtDate(next) : '—',
      textAlign: TextAlign.right,
      maxLines: 1,
      style: mono(14),
    );

    return InkWell(
      hoverColor: C.hover,
      onTap: () => openPassport(context, e),
      child: Container(
        padding: pcWide
            ? const EdgeInsets.symmetric(horizontal: 14)
            : (narrow ? const EdgeInsets.fromLTRB(9, 8, 12, 8) : const EdgeInsets.fromLTRB(9, 0, 12, 0)),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: narrow ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
          children: [
            Container(
              width: pcWide ? 110 : (narrow ? 78 : 84),
              alignment: Alignment.centerLeft,
              child: Text(
                e.inventoryNumber,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: mono(14),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: narrow ? 0 : (pcWide ? 10 : 7)),
                child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // название всегда в одну строку: если длинное — шрифт немного уменьшается
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(e.title, maxLines: 1, style: cond(16)),
                  ),
                  // на телефоне статус — под названием (отдельной колонки нет)
                  if (narrow) ...[const SizedBox(height: 4), StatusBadge.of(e)],
                  // на телефоне дата ТО — под названием, а не отдельной колонкой
                  if (narrow && showDate) ...[
                    const SizedBox(height: 4),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: 'След. ТО: ', style: body(13, color: C.muted)),
                      TextSpan(text: fmtDate(next), style: mono(13)),
                    ])),
                  ],
                ],
              ),
              ),
            ),
            if (pcWide)
              Container(
                width: 160,
                alignment: Alignment.centerLeft,
                child: Text(e.workshop, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(14)),
              ),
            if (!narrow)
              Container(
                width: 170,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 12),
                decoration: pcWide ? null : const BoxDecoration(border: Border(left: BorderSide(color: C.lineSoft))),
                child: StatusBadge.of(e),
              ),
            // вертикальная линия отделяет столбец «След. ТО»
            if (!narrow)
              Container(
                width: 136,
                alignment: Alignment.centerRight,
                decoration: pcWide ? null : const BoxDecoration(border: Border(left: BorderSide(color: C.lineSoft))),
                child: dateText,
              ),
            if (auth.isAdmin)
              Container(
                width: 40,
                alignment: Alignment.center,
                child: PopupMenuButton<String>(
                  tooltip: 'Действия',
                  icon: const Icon(Icons.more_vert, color: C.muted),
                  color: Colors.white,
                  onSelected: (v) {
                    if (v == 'edit') {
                      editEquipment(context, e);
                    } else if (v == 'state') {
                      changeEquipmentState(context, e);
                    } else {
                      deleteEquipmentWithConfirm(context, e);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'state',
                      child: Row(children: [
                        const Icon(Icons.swap_horiz, size: 18, color: C.ink),
                        const SizedBox(width: 10),
                        Text('Изменить статус', style: body(14)),
                      ]),
                    ),
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(children: [
                        const Icon(Icons.edit_outlined, size: 18, color: C.ink),
                        const SizedBox(width: 10),
                        Text('Редактировать', style: body(14)),
                      ]),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(children: [
                        const Icon(Icons.delete_outline, size: 18, color: C.red),
                        const SizedBox(width: 10),
                        Text('Удалить', style: body(14, color: C.red)),
                      ]),
                    ),
                  ],
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
