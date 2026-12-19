part of '../main.dart';

// ============================================================
// АНАЛИТИКА: расчёты, график простоев, затраты на запчасти, экспорт
// ============================================================

const monthNames = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
  'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
];

String fmtMonth(DateTime m) => '${monthNames[m.month - 1]} ${m.year}';

/// Простой по дням за последние [days] дней (последний — сегодня)
List<(DateTime, double)> downtimeByDay(int days) {
  final today = dateOnly(DateTime.now());
  final first = today.subtract(Duration(days: days - 1));
  final sums = <DateTime, double>{};
  for (final r in store.records) {
    final d = dateOnly(r.date);
    if (d.isBefore(first) || d.isAfter(today)) continue;
    sums[d] = (sums[d] ?? 0) + r.downtimeHours;
  }
  return [
    for (var i = 0; i < days; i++)
      (first.add(Duration(days: i)), sums[first.add(Duration(days: i))] ?? 0),
  ];
}

/// Топ оборудования по числу поломок за последние [days] дней
List<(Equipment, int)> topBreakdowns({int days = 365, int limit = 5}) {
  final since = DateTime.now().subtract(Duration(days: days));
  final counts = <String, int>{};
  for (final r in store.records) {
    if (r.type != WorkType.breakdown || r.date.isBefore(since)) continue;
    counts[r.equipmentId] = (counts[r.equipmentId] ?? 0) + 1;
  }
  final list = [
    for (final x in counts.entries)
      if (store.tryById(x.key) != null) (store.byId(x.key), x.value),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return list.take(limit).toList();
}

/// Записи с затратами на запчасти за месяц [month]
List<MaintenanceRecord> partsRecords(DateTime month) => store.records
    .where((r) => r.date.year == month.year && r.date.month == month.month && r.partsCost > 0)
    .toList()
  ..sort((a, b) => b.date.compareTo(a.date));

double partsTotal(DateTime month) => partsRecords(month).fold(0, (s, r) => s + r.partsCost);

/// Расход со склада за последние [days] дней: (позиция, количество, сумма), самые дорогие первыми.
/// Выдача и списание минус возвраты; корректировки — не расход.
List<(Part, double, double)> partSpend({required int days, String? equipmentId}) {
  final since = DateTime.now().subtract(Duration(days: days));
  final qty = <String, double>{};
  final amount = <String, double>{};
  for (final m in store.recentMovements) {
    if (m.createdAt.isBefore(since)) continue;
    if (equipmentId != null && m.equipmentId != equipmentId) continue;
    final sign = switch (m.type) {
      MovementType.issue || MovementType.writeoff => 1,
      MovementType.returned => -1,
      _ => 0,
    };
    if (sign == 0) continue;
    qty[m.partId] = (qty[m.partId] ?? 0) - m.qty;
    amount[m.partId] = (amount[m.partId] ?? 0) + sign * m.amount;
  }
  final list = <(Part, double, double)>[
    for (final x in qty.entries)
      if (x.value > 0)
        if (store.tryPartById(x.key) case final p?) (p, x.value, max(0.0, amount[x.key] ?? 0)),
  ]..sort((a, b) => b.$3.compareTo(a.$3));
  return list;
}

/// Стоимость всего склада по ценам партий
double stockTotalValue() => store.parts.fold(0, (s, p) => s + store.valueOf(p));

/// Экспорт всей аналитики в один CSV
Future<void> exportAnalytics(BuildContext context) {
  final eq = store.equipment;
  int count(DisplayStatus s) => eq.where((e) => store.status(e) == s).length;
  final month = DateTime(DateTime.now().year, DateTime.now().month);
  String h(double v) => csvHours(v);

  return saveCsv(context, 'Аналитика_ТО_$_stamp', [
    ['Аналитика на ${fmtDate(DateTime.now())}'],
    [],
    ['Состояние оборудования', 'Количество'],
    ['Работает', count(DisplayStatus.ok)],
    ['ТО просрочено / нужно ТО', count(DisplayStatus.needService)],
    ['В ремонте', count(DisplayStatus.repair)],
    [],
    ['Топ-5 по поломкам (12 месяцев)', 'Инв. №', 'Поломок'],
    for (final (e, n) in topBreakdowns()) [e.title, e.inventoryNumber, n],
    [],
    ['Затраты на запчасти: ${fmtMonth(month)}', '', partsTotal(month).toStringAsFixed(2).replaceAll('.', ',')],
    [],
    ['Простой по дням (30 дней)', 'Часы'],
    for (final (d, v) in downtimeByDay(30)) [fmtDate(d), h(v)],
  ]);
}

// ------------------------------------------------------------
// ГРАФИК ПРОСТОЕВ ПО ДНЯМ
// ------------------------------------------------------------

class DowntimeChartScreen extends StatefulWidget {
  const DowntimeChartScreen({super.key});

  @override
  State<DowntimeChartScreen> createState() => _DowntimeChartScreenState();
}

class _DowntimeChartScreenState extends State<DowntimeChartScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final data = downtimeByDay(_days);
            final total = data.fold<double>(0, (s, x) => s + x.$2);
            final daysWith = data.where((x) => x.$2 > 0).length;
            final worst = data.reduce((a, b) => b.$2 > a.$2 ? b : a);

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                DetailTopBar(
                  caption: 'Аналитика',
                  trailing: ToolButton(
                    label: 'Экспорт',
                    icon: Icons.file_download_outlined,
                    onPressed: () => saveCsv(context, 'Простои_по_дням_$_stamp', [
                      ['Дата', 'Простой, ч'],
                      for (final (d, v) in data) [fmtDate(d), csvHours(v)],
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                  child: Text('Простои по дням', style: cond(30)),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final d in const [7, 30, 90])
                      SelectChip(label: '$d дней', selected: _days == d, onTap: () => setState(() => _days = d)),
                  ],
                ),
                const SizedBox(height: 14),
                WhiteBox(
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        StatCell(value: fmtDowntime(total), label: 'простой за период', color: C.orange),
                        const VerticalDivider(width: 1, color: C.lineSoft),
                        StatCell(value: '$daysWith', label: 'дней с простоем'),
                        const VerticalDivider(width: 1, color: C.lineSoft),
                        StatCell(
                          value: worst.$2 > 0 ? fmtShort(worst.$1) : '—',
                          label: worst.$2 > 0 ? 'худший день: ${fmtDowntime(worst.$2)}' : 'худший день',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                WhiteBox(
                  padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
                  child: total == 0
                      ? const EmptyState(
                          icon: Icons.insights,
                          title: 'Простоев не было',
                          text: 'За выбранный период ни в одной записи не указан простой.',
                        )
                      : DowntimeBarChart(data: data),
                ),
                const SizedBox(height: 8),
                Text('Наведите на столбец, чтобы увидеть точное значение.', style: body(12, color: C.muted)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Столбчатый график: один ряд, ось часов слева, даты снизу
class DowntimeBarChart extends StatelessWidget {
  final List<(DateTime, double)> data;
  final double height;

  const DowntimeBarChart({super.key, required this.data, this.height = 220});

  /// «Красивый» верх шкалы: 1, 2, 5, 10, 20…
  static double _niceMax(double v) {
    if (v <= 0) return 1;
    var step = 1.0;
    while (step * 10 < v) {
      step *= 10;
    }
    for (final m in [1, 2, 5, 10]) {
      if (step * m >= v) return step * m;
    }
    return step * 10;
  }

  @override
  Widget build(BuildContext context) {
    final chartHeight = height;
    final maxV = _niceMax(data.map((x) => x.$2).reduce(max));
    final labelEvery = data.length <= 7 ? 1 : (data.length <= 31 ? 5 : 15);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Ось значений
        SizedBox(
          width: 36,
          height: chartHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final f in const [1.0, 0.5, 0.0])
                Text('${fmtHours(maxV * f)} ч', style: body(11, color: C.muted)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: [
              SizedBox(
                height: chartHeight,
                child: Stack(
                  children: [
                    // Сетка: приглушённые линии
                    Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Container(height: 1, color: i == 2 ? C.line : C.lineSoft),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (d, v) in data)
                          Expanded(
                            child: Tooltip(
                              message: '${fmtDate(d)}: ${fmtDowntime(v)} простоя',
                              waitDuration: Duration.zero,
                              child: Container(
                                // вся высота колонки ловит наведение, а не только столбик
                                color: Colors.transparent,
                                alignment: Alignment.bottomCenter,
                                padding: const EdgeInsets.symmetric(horizontal: 1),
                                child: v <= 0
                                    ? const SizedBox(height: 1)
                                    : Container(
                                        height: max(2, chartHeight * v / maxV),
                                        constraints: const BoxConstraints(maxWidth: 28),
                                        color: C.orange,
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (var i = 0; i < data.length; i++)
                    Expanded(
                      child: (data.length - 1 - i) % labelEvery == 0
                          ? Text(
                              '${two(data[i].$1.day)}.${two(data[i].$1.month)}',
                              textAlign: TextAlign.center,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: body(10, color: C.muted),
                            )
                          : const SizedBox(),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// ЗАТРАТЫ НА ЗАПЧАСТИ ЗА МЕСЯЦ
// ------------------------------------------------------------

class PartsCostScreen extends StatefulWidget {
  const PartsCostScreen({super.key});

  @override
  State<PartsCostScreen> createState() => _PartsCostScreenState();
}

class _PartsCostScreenState extends State<PartsCostScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  bool get _isCurrent => _month.year == DateTime.now().year && _month.month == DateTime.now().month;

  void _shift(int delta) => setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final list = partsRecords(_month);
            final total = list.fold<double>(0, (s, r) => s + r.partsCost);
            final prev = partsTotal(DateTime(_month.year, _month.month - 1));
            final byEquipment = <String, double>{};
            for (final r in list) {
              byEquipment[r.equipmentId] = (byEquipment[r.equipmentId] ?? 0) + r.partsCost;
            }
            final top = byEquipment.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                DetailTopBar(
                  caption: 'Аналитика',
                  trailing: ToolButton(
                    label: 'Экспорт',
                    icon: Icons.file_download_outlined,
                    onPressed: () => list.isEmpty
                        ? showSoon(context, 'За этот месяц затрат нет')
                        : saveCsv(context, 'Затраты_на_запчасти_${_month.year}-${two(_month.month)}', [
                            ['Дата', 'Инв. №', 'Оборудование', 'Вид работ', 'Запчасти', 'Стоимость, ₽'],
                            for (final r in list)
                              [
                                fmtDate(r.date),
                                store.tryById(r.equipmentId)?.inventoryNumber,
                                store.tryById(r.equipmentId)?.title,
                                r.type.label,
                                r.parts,
                                r.partsCost.toStringAsFixed(2).replaceAll('.', ','),
                              ],
                            ['', '', '', '', 'Итого', total.toStringAsFixed(2).replaceAll('.', ',')],
                          ]),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                  child: Text('Затраты на запчасти', style: cond(30)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SquareIconButton(icon: Icons.chevron_left, tooltip: 'Предыдущий месяц', onPressed: () => _shift(-1)),
                    Expanded(child: Text(fmtMonth(_month), textAlign: TextAlign.center, style: cond(20))),
                    Opacity(
                      opacity: _isCurrent ? 0.3 : 1,
                      child: SquareIconButton(
                        icon: Icons.chevron_right,
                        tooltip: 'Следующий месяц',
                        onPressed: _isCurrent ? () {} : () => _shift(1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DashedBox(
                  color: C.orange,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ИТОГО ЗА МЕСЯЦ', style: caps()),
                      const SizedBox(height: 4),
                      Text(fmtMoney(total), style: cond(32, color: C.orange)),
                      const SizedBox(height: 2),
                      Text(
                        'Записей с запчастями: ${list.length} · прошлый месяц: ${fmtMoney(prev)}',
                        style: body(14),
                      ),
                    ],
                  ),
                ),
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Затрат нет',
                    text: 'В этом месяце нет записей со стоимостью запчастей. '
                        'Стоимость указывается в форме новой записи журнала.',
                  )
                else ...[
                  const SizedBox(height: 18),
                  Text('По оборудованию', style: cond(20)),
                  const SizedBox(height: 8),
                  WhiteBox(
                    child: Column(
                      children: [
                        for (final x in top)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(store.tryById(x.key)?.title ?? '—',
                                      style: cond(17)),
                                ),
                                Text(fmtMoney(x.value), style: cond(17)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Записи', style: cond(20)),
                  const SizedBox(height: 8),
                  WhiteBox(
                    child: Column(children: [const RecordHeader(showEquipment: true), for (final r in list) RecordRow(record: r, showEquipment: true)]),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
