part of '../main.dart';

// ============================================================
// БЮДЖЕТ РЕМОНТОВ: план на станок и год, факт — стоимость запчастей из журнала.
// Цех — сумма его станков.
// ============================================================

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  int _year = DateTime.now().year;

  Future<void> _editPlan(Equipment e) async {
    final c = TextEditingController(text: _plan(e) == 0 ? '' : _plan(e).toStringAsFixed(0));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('План на $_year', style: cond(22)),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: e.title, suffixText: '₽'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text) ?? 0), child: Text('Сохранить', style: cond(16, color: C.orange))),
        ],
      ),
    );
    c.dispose();
    if (value != null && value >= 0) store.setBudgetPlan(_year, e.id, value);
  }

  double _plan(Equipment e) => store.budgetPlan(_year, e.id);
  double _fact(Equipment e) => store.budgetFact(_year, e.id);

  Widget _amounts(double plan, double fact) {
    final over = plan > 0 && fact > plan;
    Widget cell(String text, {Color color = C.ink}) =>
        SizedBox(width: 104, child: Text(text, textAlign: TextAlign.right, style: mono(14, color: color)));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        cell(fmtMoney(plan)),
        cell(fmtMoney(fact)),
        cell(plan == 0 ? '—' : fmtMoney(plan - fact).replaceFirst('-', '−'), color: over ? C.red : C.green),
      ],
    );
  }

  Widget _head() => Container(
        color: C.tableHead,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(child: Text('ЦЕХ / СТАНОК', style: caps(size: 12))),
            for (final t in const ['ПЛАН', 'ФАКТ', 'ОСТАТОК'])
              SizedBox(width: 104, child: Text(t, textAlign: TextAlign.right, style: caps(size: 12))),
          ],
        ),
      );

  Widget _machine(Equipment e, bool narrow) {
    final plan = _plan(e);
    final fact = _fact(e);
    return InkWell(
      hoverColor: C.hover,
      onTap: () => _editPlan(e),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.lineSoft))),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title, style: body(14)),
                  Text('План ${fmtMoney(plan)} · факт ${fmtMoney(fact)}', style: body(12, color: plan > 0 && fact > plan ? C.red : C.muted)),
                ],
              )
            : Row(children: [Expanded(child: Text('${e.inventoryNumber} · ${e.title}', style: body(14))), _amounts(plan, fact)]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final narrow = isNarrow(context);
        final byShop = <String, List<Equipment>>{};
        for (final e in store.equipment) {
          (byShop[e.workshop.isEmpty ? 'Без цеха' : e.workshop] ??= []).add(e);
        }
        final shops = byShop.keys.toList()..sort();
        double sum(Iterable<Equipment> l, double Function(Equipment) f) => l.fold(0, (s, e) => s + f(e));
        final plan = sum(store.equipment, _plan);
        final fact = sum(store.equipment, _fact);

        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(title: 'Бюджет ремонтов', trailing: YearSwitch(year: _year, onChanged: (y) => setState(() => _year = y))),
            if (!store.opsReady)
              opsNotReady
            else ...[
              const SizedBox(height: 14),
              pcKpiRow([
                PcKpiCard(value: fmtMoney(plan), label: 'план'),
                PcKpiCard(value: fmtMoney(fact), label: 'факт'),
                PcKpiCard(value: fmtMoney(plan - fact).replaceFirst('-', '−'), label: 'остаток'),
              ]),
              const SizedBox(height: 8),
              Text('Факт — стоимость запчастей в записях журнала. Нажмите на станок, чтобы задать план.', style: body(12, color: C.muted)),
              const SizedBox(height: 14),
              WhiteBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!narrow) _head(),
                    for (final s in shops) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: const BoxDecoration(color: C.bg, border: Border(top: BorderSide(color: C.line))),
                        child: narrow
                            ? Text('$s: план ${fmtMoney(sum(byShop[s]!, _plan))}, факт ${fmtMoney(sum(byShop[s]!, _fact))}', style: body(14))
                            : Row(children: [Expanded(child: Text(s, style: cond(17))), _amounts(sum(byShop[s]!, _plan), sum(byShop[s]!, _fact))]),
                      ),
                      for (final e in byShop[s]!) _machine(e, narrow),
                    ],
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
