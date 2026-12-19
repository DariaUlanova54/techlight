part of '../main.dart';

// ============================================================
// ВКЛАДКА «ЖУРНАЛ»
// ============================================================

class JournalPage extends StatefulWidget {
  const JournalPage({super.key});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  final _search = TextEditingController();
  String _query = '';
  String? _equipmentId; // null = всё оборудование

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(MaintenanceRecord r) {
    if (_equipmentId != null && r.equipmentId != _equipmentId) return false;
    if (_query.isEmpty) return true;
    final e = store.tryById(r.equipmentId);
    final text = [
      r.type.label,
      r.description,
      r.parts,
      r.comment,
      r.master,
      r.unit,
      fmtDate(r.date),
      e?.title ?? '',
      e?.inventoryNumber ?? '',
    ].join(' ').toLowerCase();
    return _query.toLowerCase().split(' ').where((w) => w.isNotEmpty).every(text.contains);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (_equipmentId != null && store.tryById(_equipmentId!) == null) _equipmentId = null;
        final all = [...store.records]..sort((a, b) => b.date.compareTo(a.date));
        final shown = all.where(_matches).toList();
        final filtered = _query.isNotEmpty || _equipmentId != null;
        final equipment = [...store.equipment]..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));

        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'Журнал работ',
              note: (filtered ? '${shown.length} из ${all.length} зап.' : '${all.length} зап.'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isNarrow(context))
                    SquareIconButton(
                      icon: Icons.file_download_outlined,
                      tooltip: 'Экспорт',
                      onPressed: () => shown.isEmpty
                          ? showSoon(context, 'Нет записей для экспорта')
                          : exportJournal(context, shown),
                    )
                  else
                    ToolButton(
                      label: 'Экспорт',
                      icon: Icons.file_download_outlined,
                      onPressed: () => shown.isEmpty
                          ? showSoon(context, 'Нет записей для экспорта')
                          : exportJournal(context, shown),
                    ),
                ],
              ),
            ),
            if (all.isEmpty)
              const EmptyState(
                icon: Icons.menu_book_outlined,
                title: 'В журнале ещё нет записей',
                text: 'Откройте паспорт оборудования и нажмите «Внести запись» или «Поломка» — '
                    'записи появятся здесь.',
              )
            else ...[
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: 'Поиск: описание, запчасти, исполнитель, комментарий…',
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
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: FilterMenu<String?>(
                  label: 'Оборудование',
                  value: _equipmentId,
                  options: [
                    (null, 'Всё'),
                    for (final e in equipment) (e.id, '${e.inventoryNumber} · ${e.title}'),
                  ],
                  onChanged: (v) => setState(() => _equipmentId = v),
                ),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                const EmptyState(
                  icon: Icons.search_off,
                  title: 'Ничего не найдено',
                  text: 'Измените запрос или выберите другое оборудование.',
                )
              else
                WhiteBox(
                  child: Column(children: [const RecordHeader(showEquipment: true), for (final r in shown) RecordRow(record: r, showEquipment: true)]),
                ),
            ],
          ],
        );
      },
    );
  }
}
