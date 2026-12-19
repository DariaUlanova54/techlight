part of '../main.dart';

// ============================================================
// ВКЛАДКА «АНАЛИТИКА»
// ============================================================

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  int _days = 30; // ПК: период показателей

  void _push(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final eq = store.equipment;

        final since = DateTime.now().subtract(const Duration(days: 30));
        final recent = store.records.where((r) => r.date.isAfter(since)).toList();

        final byEquipment = <String, double>{};
        for (final r in recent) {
          byEquipment[r.equipmentId] = (byEquipment[r.equipmentId] ?? 0) + r.downtimeHours;
        }
        final top = byEquipment.entries.where((x) => x.value > 0 && store.tryById(x.key) != null).toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final topBreak = topBreakdowns();

        final export = ToolButton(
          label: 'Экспорт',
          icon: Icons.file_download_outlined,
          onPressed: () => exportAnalytics(context),
        );

        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'Аналитика',
              note: isNarrow(context) ? '$_days дней' : 'за последние $_days дней',
              trailing: isPcUi
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilterMenu<int>(
                          label: 'Период',
                          value: _days,
                          options: const [(30, '30 дней'), (7, '7 дней'), (90, '90 дней')],
                          onChanged: (v) => setState(() => _days = v),
                        ),
                        const SizedBox(width: 10),
                        export,
                      ],
                    )
                  : SquareIconButton(icon: Icons.file_download_outlined, tooltip: 'Экспорт', onPressed: () => exportAnalytics(context)),
            ),
            if (eq.isEmpty)
              const EmptyState(
                icon: Icons.bar_chart,
                title: 'Пока нечего анализировать',
                text: 'Добавьте оборудование и вносите записи в журнал — здесь появятся простои, '
                    'поломки и затраты на запчасти.',
              )
            else
              ..._pcBlocks(context, recent, top, topBreak),
            const SizedBox(height: 24),
            const AppVersionLabel(),
          ],
        );
      },
    );
  }

  /// Изменение к прошлому периоду: текст и цвет. Рост простоев, поломок и затрат — плохо (красный)
  (String, Color) _pcDelta(double v, String Function(double) format, String note) {
    if (v.abs() < 0.05) return ('без изменений', C.muted);
    return ('${v > 0 ? '+' : '−'}${format(v.abs())} $note', v > 0 ? C.red : C.green);
  }

  /// ПК: показатели за период, график по месяцам, топ-5, ИИ, затем остальные блоки
  List<Widget> _pcBlocks(
    BuildContext context,
    List<MaintenanceRecord> recent30,
    List<MapEntry<String, double>> top,
    List<(Equipment, int)> topBreak,
  ) {
    final since = DateTime.now().subtract(Duration(days: _days));
    final prevSince = since.subtract(Duration(days: _days));
    final cur = store.records.where((r) => r.date.isAfter(since)).toList();
    final prev = store.records.where((r) => r.date.isAfter(prevSince) && !r.date.isAfter(since)).toList();
    double hours(List<MaintenanceRecord> l) => l.fold(0, (s, r) => s + r.downtimeHours);
    int breaks(List<MaintenanceRecord> l) => l.where((r) => r.type == WorkType.breakdown).length;
    final now = DateTime.now();
    final monthCost = partsTotal(DateTime(now.year, now.month));
    final note = 'к пред. $_days дн.';

    final downtime = _pcDelta(hours(cur) - hours(prev), fmtDowntime, note);
    final breakdowns = _pcDelta((breaks(cur) - breaks(prev)).toDouble(), (v) => '${v.round()}', note);
    final parts = _pcDelta(monthCost - partsTotal(DateTime(now.year, now.month - 1)), fmtMoney, 'к прошлому');
    final low = store.lowParts.length;
    final narrow = isNarrow(context);

    final cards = <Widget>[
        PcKpiCard(
          value: fmtDowntime(hours(cur)),
          label: 'простой',
          note: downtime.$1,
          hot: true,
          onTap: () => _push(context, const DowntimeChartScreen()),
        ),
        PcKpiCard(value: '${breaks(cur)}', label: 'поломок', note: breakdowns.$1, noteColor: breakdowns.$2),
        if (!narrow) PcKpiCard(value: '${cur.length}', label: 'записей в журнале', note: 'за $_days дней'),
        PcKpiCard(
          value: fmtMoney(monthCost),
          label: 'запчасти за месяц',
          note: parts.$1,
          noteColor: parts.$2,
          onTap: () => _push(context, const PartsCostScreen()),
        ),
        if (store.warehouseReady) ...[
          PcKpiCard(value: fmtMoney(stockTotalValue()), label: 'стоимость склада', note: 'по ценам партий'),
          if (!narrow)
            PcKpiCard(
              value: '$low',
              label: 'позиций заканчивается',
              note: 'нужно заказать',
              onTap: () => _push(context, const OrderListScreen()),
            ),
        ],
    ];
    final topList = WhiteBox(
      child: _TopList(
        title: 'Топ-5 по поломкам',
        note: 'за 12 месяцев',
        empty: 'Поломок не было',
        children: [
          for (var i = 0; i < topBreak.length; i++)
            _TopRow(
              place: i + 1,
              title: topBreak[i].$1.title,
              subtitle: 'Инв. № ${topBreak[i].$1.inventoryNumber}',
              value: '${topBreak[i].$2}',
              onTap: () => openPassport(context, topBreak[i].$1),
            ),
        ],
      ),
    );

    return [
      const SizedBox(height: 14),
      if (narrow)
        // на телефоне показатели по два в ряд
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          pcKpiRow(cards.sublist(i, min(i + 2, cards.length))),
        ]
      else
        pcKpiRow(cards),
      const SizedBox(height: 14),
      if (narrow) ...[
        const WhiteBox(child: _PcMonthChart()),
        const SizedBox(height: 14),
        topList,
      ] else
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(flex: 3, child: WhiteBox(child: _PcMonthChart())),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: topList),
            ],
          ),
        ),
      const SizedBox(height: 14),
      _TrendsBox(recent: recent30, onChart: () => _push(context, const DowntimeChartScreen())),
      const SizedBox(height: 14),
      WhiteBox(
        child: _TopList(
          title: 'Больше всего простоев',
          note: 'за 30 дней',
          empty: 'Простоев не было',
          children: [
            for (final (i, x) in top.take(5).indexed)
              _TopRow(
                place: i + 1,
                title: store.byId(x.key).title,
                subtitle: 'Инв. № ${store.byId(x.key).inventoryNumber}',
                value: fmtDowntime(x.value),
                onTap: () => openPassport(context, store.byId(x.key)),
              ),
          ],
        ),
      ),
      if (store.warehouseReady && store.parts.isNotEmpty) ...[
        const SizedBox(height: 14),
        const _StockBox(),
      ],
    ];
  }
}

/// ПК: простои и затраты на запчасти за 8 месяцев одной колонкой на месяц
class _PcMonthChart extends StatelessWidget {
  const _PcMonthChart();

  static const _height = 188.0;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final narrow = isNarrow(context);
    final months = [for (var i = narrow ? 4 : 7; i >= 0; i--) DateTime(now.year, now.month - i)];
    final hours = <DateTime, double>{};
    final cost = <DateTime, double>{};
    for (final r in store.records) {
      final m = DateTime(r.date.year, r.date.month);
      hours[m] = (hours[m] ?? 0) + r.downtimeHours;
      cost[m] = (cost[m] ?? 0) + r.partsCost / 1000;
    }
    final peak = months.map((m) => (hours[m] ?? 0) + (cost[m] ?? 0)).reduce(max);
    final top = DowntimeBarChart._niceMax(peak);

    Widget legend(Color color, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, color: color),
            const SizedBox(width: 5),
            Text(text, style: body(12, color: C.muted)),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(narrow ? 'Простои и затраты' : 'Простои и затраты по месяцам', style: cond(20)),
              legend(C.graphite, 'простой, ч'),
              legend(C.orange, 'запчасти, тыс. ₽'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: peak <= 0
              ? SizedBox(
                  height: _height,
                  child: Center(child: Text('Простоев и затрат не было', style: body(14, color: C.muted))),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 32,
                      height: _height,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final f in const [1.0, 0.75, 0.5, 0.25, 0.0])
                            Text(fmtHours(top * f), style: body(11, color: C.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        children: [
                          SizedBox(
                            height: _height,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (final m in months)
                                  Expanded(
                                    child: Tooltip(
                                      message: '${fmtMonth(m)}: простой ${fmtDowntime(hours[m] ?? 0)}, '
                                          'запчасти ${fmtMoney((cost[m] ?? 0) * 1000)}',
                                      waitDuration: Duration.zero,
                                      child: Container(
                                        color: Colors.transparent,
                                        alignment: Alignment.bottomCenter,
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 34),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: [
                                              Container(height: _height * (cost[m] ?? 0) / top, color: C.orange),
                                              Container(height: _height * (hours[m] ?? 0) / top, color: C.graphite),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final m in months)
                                Expanded(
                                  child: Text(
                                    monthNames[m.month - 1].substring(0, 3),
                                    textAlign: TextAlign.center,
                                    style: body(11, color: C.muted),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Строка «ТехЛайт · версия 0.1.2» — видно, какая версия установлена
class AppVersionLabel extends StatelessWidget {
  const AppVersionLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snap) {
        final v = snap.data;
        return Center(
          child: Text(
            v == null ? 'ТехЛайт' : 'ТехЛайт · версия ${v.version} (сборка ${(int.tryParse(v.buildNumber) ?? 0) % 1000})',
            style: caps(size: 12),
          ),
        );
      },
    );
  }
}

/// Колонка рейтинга: заголовок и до пяти строк
class _TopList extends StatelessWidget {
  final String title;
  final String note;
  final String empty;
  final List<Widget> children;

  const _TopList({required this.title, required this.note, required this.empty, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text(title, style: cond(18))),
              Text(note.toUpperCase(), style: caps(size: 11)),
            ],
          ),
        ),
        if (children.isEmpty)
          Padding(padding: const EdgeInsets.all(12), child: Text(empty, style: body(14, color: C.muted)))
        else
          ...children,
      ],
    );
  }
}

class _TopRow extends StatelessWidget {
  final int place;
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback onTap;

  const _TopRow({
    required this.place,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      hoverColor: C.hover,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          children: [
            SizedBox(width: 26, child: Text('$place', style: cond(16, color: C.muted))),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: cond(16)),
                  Text(subtitle, style: body(12, color: C.muted)),
                ],
              ),
            ),
            Text(value, style: mono(16)),
          ],
        ),
      ),
    );
  }
}

/// Блок «Склад»: стоимость, расход за 30 дней, топ-5 расходуемых позиций
class _StockBox extends StatelessWidget {
  const _StockBox();

  @override
  Widget build(BuildContext context) {
    final spend = partSpend(days: 30);
    final total = spend.fold<double>(0, (s, x) => s + x.$3);
    final low = store.lowParts.length;

    return WhiteBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BoxTitle(title: 'Склад', note: 'расход за 30 дней'),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatCell(value: fmtMoney(stockTotalValue()), label: 'стоимость склада'),
                const VerticalDivider(width: 1, color: C.lineSoft),
                StatCell(value: fmtMoney(total), label: 'расход за 30 дней', color: C.orange),
                const VerticalDivider(width: 1, color: C.lineSoft),
                StatCell(value: '$low', label: 'заканчивается'),
              ],
            ),
          ),
          const Divider(height: 1, color: C.line),
          _TopList(
            title: 'Топ-5 расходуемых позиций',
            note: 'за 30 дней',
            empty: 'Расхода не было',
            children: [
              for (final (i, x) in spend.take(5).indexed)
                _TopRow(
                  place: i + 1,
                  title: x.$1.name,
                  subtitle: '${fmtQty(x.$2)} ${x.$1.unit}',
                  value: fmtMoney(x.$3),
                  onTap: () => openPart(context, x.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Блок «Динамика»: мини-график простоев и распределение работ по видам за 30 дней
class _TrendsBox extends StatelessWidget {
  final List<MaintenanceRecord> recent;
  final VoidCallback onChart;

  const _TrendsBox({required this.recent, required this.onChart});

  @override
  Widget build(BuildContext context) {
    final data = downtimeByDay(30);
    final hasDowntime = data.any((x) => x.$2 > 0);

    final chart = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BoxTitle(title: 'Простои по дням', note: 'за 30 дней', onTap: onChart),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 12, 10),
          child: hasDowntime
              ? DowntimeBarChart(data: data, height: 120)
              : SizedBox(
                  height: 120,
                  child: Center(child: Text('Простоев не было', style: body(14, color: C.muted))),
                ),
        ),
      ],
    );

    final total = recent.length;
    final byType = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _BoxTitle(title: 'Работы по видам', note: 'за 30 дней'),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            children: [
              for (final t in const [WorkType.maintenance, WorkType.inspection, WorkType.repair, WorkType.breakdown])
                _TypeBar(type: t, count: recent.where((r) => r.type == t).length, total: total),
            ],
          ),
        ),
      ],
    );

    return WhiteBox(
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 760) {
          return Column(children: [chart, const Divider(height: 1, color: C.line), byType]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: chart),
              const VerticalDivider(width: 1, color: C.line),
              Expanded(flex: 2, child: byType),
            ],
          ),
        );
      }),
    );
  }
}

class _BoxTitle extends StatelessWidget {
  final String title;
  final String note;
  final VoidCallback? onTap;

  const _BoxTitle({required this.title, required this.note, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      hoverColor: C.hover,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: Text(title, style: cond(18))),
            Text(note.toUpperCase(), style: caps(size: 11)),
            if (onTap != null) const Icon(Icons.chevron_right, size: 18, color: C.muted),
          ],
        ),
      ),
    );
  }
}

/// Строка «Плановое ТО ▇▇▇▇▇ 4»
class _TypeBar extends StatelessWidget {
  final WorkType type;
  final int count;
  final int total;

  const _TypeBar({required this.type, required this.count, required this.total});

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : count / total;
    final color = type == WorkType.inspection ? C.muted : type.color;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(type.icon, size: 16, color: color),
          const SizedBox(width: 8),
          SizedBox(width: 104, child: Text(type.label, style: body(13))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.zero,
              child: LinearProgressIndicator(
                value: share,
                minHeight: 10,
                color: color,
                backgroundColor: C.lineSoft,
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text('$count', textAlign: TextAlign.right, style: mono(14)),
          ),
        ],
      ),
    );
  }
}
