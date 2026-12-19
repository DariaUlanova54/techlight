part of '../main.dart';

// ============================================================
// ГОДОВОЙ ГРАФИК ППР: наряды создаются сами из интервала ТО и закрываются записью «Плановое ТО»
// ============================================================

const opsNotReady = EmptyState(
  icon: Icons.storage_outlined,
  title: 'Модуль не подключён',
  text: 'Администратору нужно выполнить файл supabase/operations.sql в Supabase → SQL Editor и перезапустить приложение.',
);

/// Выбор года: «‹ 2026 ›»
class YearSwitch extends StatelessWidget {
  final int year;
  final ValueChanged<int> onChanged;

  const YearSwitch({super.key, required this.year, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SquareIconButton(icon: Icons.chevron_left, tooltip: 'Предыдущий год', onPressed: () => onChanged(year - 1)),
        SizedBox(width: 56, child: Text('$year', textAlign: TextAlign.center, style: cond(20))),
        SquareIconButton(icon: Icons.chevron_right, tooltip: 'Следующий год', onPressed: () => onChanged(year + 1)),
      ],
    );
  }
}

class PprPage extends StatefulWidget {
  const PprPage({super.key});

  @override
  State<PprPage> createState() => _PprPageState();
}

class _PprPageState extends State<PprPage> {
  int _year = DateTime.now().year;

  void _open(WorkOrder o) {
    final e = store.tryById(o.equipmentId);
    if (e == null) return;
    if (o.done) {
      final r = store.records.where((x) => x.id == o.recordId).firstOrNull;
      if (r == null) {
        showSoon(context, 'Запись журнала не найдена');
      } else {
        Navigator.push(context, MaterialPageRoute(builder: (_) => RecordScreen(record: r)));
      }
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => AddRecordScreen(equipment: e, initialType: WorkType.maintenance)));
  }

  Widget _grid(List<WorkOrder> orders) {
    final equipment = store.equipment.where((e) => orders.any((o) => o.equipmentId == e.id)).toList()
      ..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));
    return WhiteBox(
      child: Column(
        children: [
          Container(
            color: C.tableHead,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 240, child: Text('ОБОРУДОВАНИЕ', style: caps(size: 12))),
                for (final m in monthNames)
                  Expanded(child: Text(m.substring(0, 3).toUpperCase(), textAlign: TextAlign.center, style: caps(size: 12))),
              ],
            ),
          ),
          for (final e in equipment)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.lineSoft))),
              child: Row(
                children: [
                  SizedBox(width: 240, child: Text('${e.inventoryNumber} · ${e.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: body(14))),
                  for (var m = 1; m <= 12; m++)
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 4,
                        children: [
                          for (final o in orders.where((o) => o.equipmentId == e.id && o.plannedDate.month == m))
                            InkWell(
                              onTap: () => _open(o),
                              child: Tooltip(
                                message: '${fmtDate(o.plannedDate)} · ${o.statusInfo.$1}',
                                child: Text(two(o.plannedDate.day), style: mono(14, color: o.statusInfo.$2)),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _list(List<WorkOrder> orders) {
    return [
      for (var m = 1; m <= 12; m++)
        if (orders.any((o) => o.plannedDate.month == m)) ...[
          SectionTitle(monthNames[m - 1]),
          WhiteBox(
            child: Column(
              children: [
                for (final o in orders.where((o) => o.plannedDate.month == m))
                  InkWell(
                    hoverColor: C.hover,
                    onTap: () => _open(o),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                      child: Row(
                        children: [
                          SizedBox(width: 72, child: Text(fmtShort(o.plannedDate), style: mono(13, color: C.muted))),
                          Expanded(child: Text(store.tryById(o.equipmentId)?.title ?? '—', style: body(14))),
                          const SizedBox(width: 8),
                          Text(o.statusInfo.$1, style: body(13, color: o.statusInfo.$2)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final orders = store.workOrders.where((o) => o.plannedDate.year == _year).toList();
        final wide = MediaQuery.sizeOf(context).width >= 1000;
        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'График ППР',
              trailing: YearSwitch(year: _year, onChanged: (y) => setState(() => _year = y)),
            ),
            if (!store.opsReady)
              opsNotReady
            else if (orders.isEmpty)
              const EmptyState(
                icon: Icons.event_note,
                title: 'Нарядов на этот год нет',
                text: 'График строится на текущий и следующий год из интервала ТО в паспорте станка.',
              )
            else ...[
              const SizedBox(height: 14),
              pcKpiRow([
                PcKpiCard(value: '${orders.where((o) => !o.done && !o.overdue).length}', label: 'в плане'),
                PcKpiCard(value: '${orders.where((o) => o.overdue).length}', label: 'просрочено'),
                PcKpiCard(value: '${orders.where((o) => o.done).length}', label: 'выполнено'),
              ]),
              const SizedBox(height: 14),
              if (wide) _grid(orders) else ..._list(orders),
            ],
          ],
        );
      },
    );
  }
}
