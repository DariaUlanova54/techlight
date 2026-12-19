part of '../main.dart';

// ============================================================
// ОБОЛОЧКА ПК: панель вкладок слева и верхняя строка.
// На телефоне вместо неё — нижнее меню (home_screen.dart).
// ============================================================

class PcShell extends StatefulWidget {
  const PcShell({super.key});

  @override
  State<PcShell> createState() => _PcShellState();
}

class _PcShellState extends State<PcShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final main = <(IconData, String, Widget)>[
      (Icons.precision_manufacturing, 'Оборудование', const EquipmentListPage()),
      (Icons.menu_book, 'Журнал', const JournalPage()),
      (Icons.inventory_2, 'Склад', const WarehousePage()),
      (Icons.bar_chart, 'Аналитика', const ReportsPage()),
      (Icons.event_note, 'График ППР', const PprPage()),
      (Icons.checklist, 'Обходы', const ChecklistsPage()),
      (Icons.shopping_cart, 'Закупки', purchasesModule),
      if (auth.isAdmin) (Icons.account_balance_wallet, 'Бюджет', const BudgetPage()),
      if (auth.isAdmin) (Icons.auto_awesome, 'ИИ-отчёты', aiModule),
    ];
    final admin = <(IconData, String, Widget)>[
      if (auth.isAdmin) (Icons.group, 'Пользователи', const UsersScreen(embedded: true)),
    ];
    final all = [...main, ...admin];

    Widget tab(int i) => _RailTab(
          icon: all[i].$1,
          label: all[i].$2,
          selected: i == _tab,
          onTap: () => setState(() => _tab = i),
        );

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 100,
            color: C.graphite,
            child: Column(
              children: [
                const SizedBox(height: 60, child: Center(child: Icon(Icons.settings, size: 38, color: C.gear))),
                const SizedBox(height: 8),
                // вкладок много: на невысоком экране список прокручивается
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < main.length; i++) tab(i),
                      if (admin.isNotEmpty) ...[
                        Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), color: Colors.white38),
                        for (var i = main.length; i < all.length; i++) tab(i),
                      ],
                    ],
                  ),
                ),
                _RailTab(
                  icon: Icons.help_outline,
                  label: 'Помощь',
                  selected: false,
                  onTap: () => HelpButton.show(context),
                ),
                SizedBox(
                  height: 56,
                  child: Center(
                    child: AppMenuButton(
                      child: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        color: Colors.white24,
                        child: Text(_initials(auth.name), style: body(13, color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: C.line)),
                  ),
                  child: Row(
                    children: [
                      const Expanded(child: PlantTitle()),
                      const PendingBadge(),
                      const NotificationBell(),
                      const SizedBox(width: 8),
                      AppMenuButton(child: Text(auth.name, style: body(13))),
                    ],
                  ),
                ),
                Expanded(child: all[_tab.clamp(0, all.length - 1)].$3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) =>
      name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
}

class _RailTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RailTab({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = selected ? C.ink : Colors.white;
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      child: InkWell(
        hoverColor: Colors.white12,
        onTap: onTap,
        child: SizedBox(
          height: 62,
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, style: body(12, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
