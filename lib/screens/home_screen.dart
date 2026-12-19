part of '../main.dart';

// ============================================================
// ГЛАВНЫЙ ЭКРАН: на телефоне — верхняя строка и нижнее меню, на ПК — PcShell
// ============================================================

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  AppLifecycleListener? _lifecycle;
  Timer? _updateTimer;

  @override
  void initState() {
    super.initState();
    // вернулись в приложение — догружаем данные и проверяем новую версию
    _lifecycle = AppLifecycleListener(onResume: () {
      store.refreshAfterResume();
      if (mounted) checkForUpdate(context);
    });
    // пока приложение открыто — проверяем обновления раз в 15 минут
    _updateTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (mounted) checkForUpdate(context);
    });
    // после открытия главного экрана тихо проверяем, нет ли новой версии
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkForUpdate(context);
      // открытие станка по ссылке «Открыть в приложении» с гостевого сайта
      listenDeepLinks(context);
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isPcUi) return const PcShell();
    return MobileShell(tab: _tab, onTab: (i) => setState(() => _tab = i));
  }
}

/// Телефон: верхняя строка, вкладка, нижнее меню
class MobileShell extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTab;

  const MobileShell({super.key, required this.tab, required this.onTab});

  static const _tabs = <(IconData, String, Widget)>[
    (Icons.precision_manufacturing, 'Оборудование', EquipmentListPage()),
    (Icons.menu_book, 'Журнал', JournalPage()),
    (Icons.inventory_2, 'Склад', WarehousePage()),
    (Icons.bar_chart, 'Аналитика', ReportsPage()),
    (Icons.apps, 'Ещё', MorePage()),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 52,
              padding: const EdgeInsets.only(left: 12, right: 4),
              decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: C.line))),
              child: Row(
                children: [
                  const Icon(Icons.settings, size: 30, color: C.orange),
                  const SizedBox(width: 8),
                  const Expanded(child: PlantTitle()),
                  const PendingBadge(),
                  const NotificationBell(),
                  const AppMenuButton(),
                ],
              ),
            ),
            Expanded(child: _tabs[tab].$3),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: C.graphite,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: Material(
                      color: i == tab ? Colors.white : Colors.transparent,
                      child: InkWell(
                        onTap: () => onTab(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(_tabs[i].$1, size: 22, color: i == tab ? C.ink : Colors.white),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(_tabs[i].$2, maxLines: 1, style: body(11, color: i == tab ? C.ink : Colors.white)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Телефон: вкладка «Ещё» — модули, не поместившиеся в нижнее меню
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  void _open(BuildContext context, String title, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: DetailTopBar(caption: title)),
                Expanded(child: page),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Widget)>[
      (Icons.checklist, 'Обходы', 'Чек-листы осмотров', const ChecklistsPage()),
      (Icons.event_note, 'График ППР', 'Наряды на плановое ТО', const PprPage()),
      (Icons.shopping_cart, 'Закупки', 'Заявки и поставщики', purchasesModule),
      if (auth.isAdmin) (Icons.account_balance_wallet, 'Бюджет ремонтов', 'План и факт по цехам и станкам', const BudgetPage()),
      if (auth.isAdmin) (Icons.auto_awesome, 'ИИ-отчёты', 'Отчёты и чат с ИИ по журналу ТО', aiModule),
    ];
    return ListView(
      padding: pagePadding(context),
      children: [
        const PageHeader(title: 'Ещё'),
        const SizedBox(height: 14),
        WhiteBox(
          child: Column(
            children: [
              for (final (icon, title, text, page) in items)
                ListTile(
                  leading: Icon(icon, color: C.orange),
                  title: Text(title, style: body(15)),
                  subtitle: Text(text, style: body(13, color: C.muted)),
                  trailing: const Icon(Icons.chevron_right, color: C.muted),
                  onTap: () => _open(context, title, page),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
