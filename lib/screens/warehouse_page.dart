part of '../main.dart';

// ============================================================
// ВКЛАДКА «СКЛАД»: запчасти и расходники
// ============================================================

void openPart(BuildContext context, Part p) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => PartScreen(partId: p.id)));
}

class WarehousePage extends StatefulWidget {
  const WarehousePage({super.key});

  @override
  State<WarehousePage> createState() => _WarehousePageState();
}

class _WarehousePageState extends State<WarehousePage> {
  final _search = TextEditingController();
  String _query = '';
  String? _category; // null = все
  bool _lowOnly = false;
  final Set<String> _collapsed = {}; // свёрнутые категории

  /// Позиции по категориям. При поиске и фильтре «Заканчивается» показываем всё, что нашлось
  Widget _grouped(List<Part> shown) {
    const none = 'Без категории';
    final groups = <String, List<Part>>{};
    for (final p in shown) {
      (groups[p.category.isEmpty ? none : p.category] ??= []).add(p);
    }
    final names = groups.keys.toList()
      ..sort((a, b) => a == none ? 1 : (b == none ? -1 : a.compareTo(b)));
    final filtering = _query.isNotEmpty || _lowOnly;

    return WhiteBox(
      child: Column(
        children: [
          for (final name in names) ...[
            InkWell(
              onTap: filtering
                  ? null
                  : () => setState(() {
                        if (!_collapsed.remove(name)) _collapsed.add(name);
                      }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(
                  color: C.tableHead,
                  border: Border(bottom: BorderSide(color: C.line)),
                ),
                child: Row(
                  children: [
                    Icon(
                      filtering || !_collapsed.contains(name) ? Icons.expand_more : Icons.chevron_right,
                      size: 20,
                      color: C.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(name, style: cond(17))),
                    Text('${groups[name]!.length} поз.', style: body(13, color: C.muted)),
                  ],
                ),
              ),
            ),
            if (filtering || !_collapsed.contains(name))
              for (final p in groups[name]!..sort((a, b) => a.name.compareTo(b.name))) PartRow(part: p),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _push(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  bool _matches(Part p) {
    if (_category != null && p.category != _category) return false;
    if (_lowOnly && !store.isLow(p)) return false;
    final text = '${p.name} ${p.article} ${p.location} ${p.category}'.toLowerCase();
    return _query.toLowerCase().split(' ').where((w) => w.isNotEmpty).every(text.contains);
  }

  Widget _actions(List<Part> shown) {
    final narrow = isNarrow(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (auth.isAdmin)
          SizedBox(
            height: 44,
            child: OrangeButton(
              label: 'Приход',
              icon: Icons.add_box_outlined,
              onPressed: () => _push(const MovementScreen(type: MovementType.receipt)),
            ),
          ),
        if (auth.isAdmin)
          ToolButton(
            label: narrow ? 'Позиция' : 'Добавить позицию',
            icon: Icons.add,
            onPressed: () => _push(const PartFormScreen()),
          ),
        ToolButton(
          label: narrow ? 'Заказать' : 'Нужно заказать',
          icon: Icons.shopping_cart_outlined,
          onPressed: () => _push(const OrderListScreen()),
        ),
        // импорт и печать — работа за компьютером
        if (auth.isAdmin && !narrow)
          ToolButton(label: 'Импорт', icon: Icons.file_upload_outlined, onPressed: () => _push(const PartImportScreen())),
        if (auth.isAdmin && !narrow)
          ToolButton(label: 'QR-наклейки', icon: Icons.qr_code_2, onPressed: () => printPartLabels(context, shown)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = store.parts;
        final categories = all.map((p) => p.category).where((c) => c.isNotEmpty).toSet().toList()..sort();
        if (_category != null && !categories.contains(_category)) _category = null;
        final shown = all.where(_matches).toList();
        final low = store.lowParts.length;

        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'Склад',
              note: (shown.length == all.length ? '${all.length} поз.' : '${shown.length} из ${all.length} поз.'),
            ),
            if (!store.warehouseReady)
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'Склад не подключён',
                text: 'Администратору нужно выполнить файл supabase/warehouse.sql в Supabase → SQL Editor '
                    'и перезапустить приложение.',
              )
            else ...[
              const SizedBox(height: 14),
              _actions(shown),
              if (all.isEmpty)
                EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'На складе ещё нет позиций',
                  text: auth.isAdmin
                      ? 'Добавьте первую позицию или загрузите номенклатуру из Excel или CSV.'
                      : 'Позиции пока не заведены. Попросите администратора заполнить склад.',
                  actionLabel: auth.isAdmin ? 'Добавить позицию' : null,
                  onAction: auth.isAdmin ? () => _push(const PartFormScreen()) : null,
                )
              else ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: 'Название, артикул или место',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: 'Очистить',
                            onPressed: () => setState(() {
                              _search.clear();
                              _query = '';
                            }),
                          ),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                      ),
                    ),
                    if (!isPcUi) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 44,
                        child: OrangeButton(
                          label: 'QR',
                          icon: Icons.qr_code_scanner,
                          color: C.graphite,
                          onPressed: () => _push(const ScanScreen()),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (categories.isNotEmpty)
                      FilterMenu<String?>(
                        label: 'Категория',
                        value: _category,
                        options: [(null, 'Все'), for (final c in categories) (c, c)],
                        onChanged: (v) => setState(() => _category = v),
                      ),
                    SelectChip(
                      label: 'Заканчивается',
                      selected: _lowOnly,
                      onTap: () => setState(() => _lowOnly = !_lowOnly),
                    ),
                  ],
                ),
                if (low > 0) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => setState(() => _lowOnly = true),
                    child: DashedBox(
                      color: C.orange,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: C.orangeDark, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Заканчивается: $low ${plural(low, 'позиция', 'позиции', 'позиций')}',
                              style: body(14, color: C.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  const EmptyState(
                    icon: Icons.search_off,
                    title: 'Ничего не найдено',
                    text: 'Измените запрос или сбросьте фильтры.',
                  )
                else
                  _grouped(shown),
              ],
            ],
          ],
        );
      },
    );
  }
}

/// Строка позиции: название, артикул и место, остаток, статус «Мало»
class PartRow extends StatelessWidget {
  final Part part;

  const PartRow({super.key, required this.part});

  @override
  Widget build(BuildContext context) {
    final p = part;
    final low = store.isLow(p);
    final meta = [if (p.article.isNotEmpty) 'Арт. ${p.article}', p.location].where((s) => s.isNotEmpty).join(' · ');

    return InkWell(
      hoverColor: C.hover,
      onTap: () => openPart(context, p),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: cond(16)),
                  if (meta.isNotEmpty) Text(meta, style: body(13, color: C.muted)),
                ],
              ),
            ),
            if (low) ...[
              const StatusBadge(label: 'Мало', color: C.red),
              const SizedBox(width: 10),
            ],
            Text('${fmtQty(store.qtyOf(p))} ${p.unit}', style: mono(16)),
          ],
        ),
      ),
    );
  }
}

/// Выбор позиции: поиск по списку или сканер. Возвращает позицию или null
Future<Part?> pickPartSheet(BuildContext context) {
  var query = '';
  return showModalBottomSheet<Part>(
    context: context,
    backgroundColor: C.bg,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) {
        final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
        final list = store.parts
            .where((p) => words.every('${p.name} ${p.article} ${p.location}'.toLowerCase().contains))
            .toList();
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          autofocus: !hasCamera,
                          decoration: const InputDecoration(
                            hintText: 'Название или артикул',
                            prefixIcon: Icon(Icons.search),
                            isDense: true,
                          ),
                          onChanged: (v) => setSheet(() => query = v.trim()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SquareIconButton(
                        icon: Icons.qr_code_scanner,
                        tooltip: 'Сканировать QR позиции',
                        filled: true,
                        onPressed: () async {
                          final p = await Navigator.push<Part>(
                            sheet,
                            MaterialPageRoute(builder: (_) => const ScanScreen(pickPart: true)),
                          );
                          if (p != null && sheet.mounted) Navigator.pop(sheet, p);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: C.ink),
                Flexible(
                  child: list.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: EmptyState(
                            icon: Icons.search_off,
                            title: 'Ничего не найдено',
                            text: 'Проверьте запрос. Новые позиции добавляет администратор.',
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final p in list)
                              ListTile(
                                title: Text(p.name, style: body(15)),
                                subtitle: Text(
                                  [if (p.article.isNotEmpty) 'Арт. ${p.article}', p.location]
                                      .where((s) => s.isNotEmpty)
                                      .join(' · '),
                                  style: body(13, color: C.muted),
                                ),
                                trailing: Text('${fmtQty(store.qtyOf(p))} ${p.unit}', style: mono(15)),
                                onTap: () => Navigator.pop(sheet, p),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// «Нужно заказать»: позиции, которые заканчиваются, и выгрузка для снабжения
class OrderListScreen extends StatelessWidget {
  const OrderListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final list = store.lowParts..sort((a, b) => a.name.compareTo(b.name));
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                DetailTopBar(
                  caption: 'Склад',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (store.opsReady && store.isModuleEnabled('purchases') && list.isNotEmpty) ...[
                        ToolButton(
                          label: 'Создать заявки',
                          icon: Icons.add_shopping_cart,
                          onPressed: () async {
                            try {
                              final n = await store.createPurchasesForLow();
                              if (context.mounted) {
                                showSoon(context, n == 0 ? 'На все позиции заявки уже есть' : 'Создано заявок: $n');
                              }
                            } catch (e) {
                              if (context.mounted) showSoon(context, stockErrorText(e));
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      ToolButton(
                        label: 'Экспорт',
                        icon: Icons.file_download_outlined,
                        onPressed: () => list.isEmpty
                            ? showSoon(context, 'Заказывать пока нечего')
                            : exportOrderList(context, list),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                  child: Text('Нужно заказать', style: cond(30)),
                ),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.check_circle_outline,
                    title: 'Заказывать нечего',
                    text: 'Все позиции выше минимального остатка.',
                  )
                else
                  WhiteBox(
                    child: Column(
                      children: [
                        for (final p in list)
                          InkWell(
                            hoverColor: C.hover,
                            onTap: () => openPart(context, p),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.name, style: cond(16)),
                                        Text(
                                          'Осталось ${fmtQty(store.qtyOf(p))} ${p.unit}, минимум ${fmtQty(p.minQty)} ${p.unit}',
                                          style: body(13, color: C.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right, color: C.muted),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
