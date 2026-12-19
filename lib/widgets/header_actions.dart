part of '../main.dart';

// ============================================================
// СТАТУСЫ, УВЕДОМЛЕНИЯ, ПОМОЩЬ, ПУСТЫЕ СОСТОЯНИЯ, ФИЛЬТРЫ
// ============================================================

/// Статус цветным текстом, без плашки: Работает (зелёный) · ТО просрочено (жёлтый) · В ремонте (красный).
/// Только для столбца «Статус»
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  factory StatusBadge.of(Equipment e) {
    final (label, color) = statusInfo(e);
    return StatusBadge(label: label, color: color);
  }

  @override
  Widget build(BuildContext context) {
    return Text(label, style: body(13, color: color), overflow: TextOverflow.ellipsis);
  }
}

/// Сколько записей журнала ещё не отправлено. Нажатие — отправить сейчас
class PendingBadge extends StatelessWidget {
  const PendingBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final n = store.pendingCount;
        if (n == 0) return const SizedBox.shrink();
        final error = store.pendingError;
        return InkWell(
          onTap: () {
            store.flushPendingRecords();
            showSoon(context, error ?? 'Не отправлено записей: $n. Отправятся, когда появится связь');
          },
          child: Tooltip(
            message: 'Не отправлено записей: $n',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, size: 18, color: error == null ? C.yellow : C.red),
                  const SizedBox(width: 4),
                  Text('Не отправлено: $n', style: body(12, color: error == null ? C.yellow : C.red)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// ПК: колокольчик с квадратным счётчиком
class _PcBell extends StatelessWidget {
  final String? text;

  const _PcBell({this.text});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.notifications_none, size: 20),
        if (text != null)
          Positioned(
            top: -6,
            right: -8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              color: C.orange,
              child: Text(text!, style: body(11, color: Colors.white)),
            ),
          ),
      ],
    );
  }
}

/// Колокольчик с числом уведомлений
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final count = store.unreadCount;
        return IconButton(
          tooltip: 'Уведомления',
          visualDensity: VisualDensity.compact,
          onPressed: () => _open(context),
          icon: _PcBell(text: count == 0 ? null : (count > 99 ? '99+' : '$count')),
        );
      },
    );
  }

  void _open(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: C.bg,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (sheet) => ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          // Прочитанные уведомления удаляются из списка
          final list = store.notices().where((n) => !store.isRead(n)).toList();
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
                  child: Row(
                    children: [
                      Expanded(child: Text('Уведомления', style: cond(24))),
                      if (list.isNotEmpty)
                        TextButton.icon(
                          onPressed: store.markAllRead,
                          icon: Icon(Icons.done_all, size: 18, color: C.orange),
                          label: Text('Прочитать все', style: cond(14, color: C.orange)),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: C.ink),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: EmptyState(
                      icon: Icons.notifications_off_outlined,
                      title: 'Уведомлений нет',
                      text: 'Всё в порядке: ТО по графику, ремонтов нет, запчастей хватает.',
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final n in list) _tile(context, sheet, n),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }

  /// По нажатию уведомление прочитано и удаляется из списка
  Widget _tile(BuildContext context, BuildContext sheet, AppNotice n) {
    return ListTile(
      leading: Icon(n.icon, color: n.color),
      title: Text(n.title, style: body(15)),
      subtitle: Text(n.subtitle, style: body(13, color: C.muted)),
      trailing: n.equipmentId != null || n.partId != null ? const Icon(Icons.chevron_right, color: C.muted) : null,
      onTap: () {
        store.markRead(n);
        if (n.partId != null) {
          final p = store.tryPartById(n.partId!);
          if (p == null) return;
          Navigator.pop(sheet);
          openPart(context, p);
          return;
        }
        if (n.equipmentId == null) return;
        final e = store.tryById(n.equipmentId!);
        if (e == null) return;
        Navigator.pop(sheet);
        openPassport(context, e);
      },
    );
  }
}

/// Кнопка «?» — краткая справка по приложению
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});

  static const _sections = [
    (Icons.precision_manufacturing_outlined, 'Оборудование',
        'Список всех станков. Ищите по названию или инв. номеру, фильтруйте по статусу, типу и дате ТО, '
            'сортируйте по инв. номеру или дате ТО нажатием на заголовок столбца. Нажмите на строку, чтобы открыть паспорт.'),
    (Icons.circle, 'Статусы',
        'Зелёный — работает, ТО по графику.\nЖёлтый — ТО просрочено: срок планового ТО прошёл или ТО ещё не вносилось.\n'
            'Красный — в ремонте: внесена поломка; статус вернётся после записи «Ремонт».\n'
            'Серый — законсервирован: станок выведен из работы, о ТО не напоминает.\n'
            'Администратор может поменять статус вручную: нажмите на статус в паспорте или «⋮» в списке.'),
    (Icons.edit_note, 'Записи в журнал',
        'В паспорте нажмите «Внести запись» или «Поломка». Укажите вид работ, узел, что сделано, запчасти и их '
            'стоимость, простой и комментарий.'),
    (Icons.qr_code_scanner, 'QR-код',
        'Кнопка QR открывает сканер: наведите камеру на код станка или позиции склада либо введите инв. номер или артикул вручную.'),
    (Icons.inventory_2_outlined, 'Склад',
        'Запчасти и расходники. Остаток — это сумма движений: приход, выдача, возврат, списание, корректировка; '
            'руками его не поправить. У каждого прихода своя цена, расход списывает самые старые партии первыми. '
            'Запчасти со склада можно списать прямо в записи журнала.'),
    (Icons.menu_book_outlined, 'Журнал',
        'Все записи по всем станкам. Есть поиск, фильтр по оборудованию и выгрузка в Excel (CSV).'),
    (Icons.bar_chart, 'Аналитика',
        'Сводка состояния, график простоев по дням, топ-5 по поломкам, затраты на запчасти за месяц, экспорт.'),
    (Icons.notifications_none, 'Уведомления',
        'Колокольчик показывает просроченное и ближайшее (7 дней) ТО, оборудование в ремонте, '
            'заканчивающиеся запчасти и ошибки сохранения.'),
  ];

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.help_outline, size: 20),
      tooltip: 'Помощь',
      visualDensity: VisualDensity.compact,
      onPressed: () => show(context),
    );
  }

  /// Окно «Помощь» (открывается и из меню «⋮»)
  static Future<void> show(BuildContext context) => showDialog(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          title: Text('Помощь', style: cond(26)),
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (icon, title, text) in _sections)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: C.orange, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: cond(17)),
                              const SizedBox(height: 2),
                              Text(text, style: body(14, color: C.muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text('Понятно', style: cond(16, color: C.orange)),
            ),
          ],
        ),
      );
}

/// Меню «⋮» в шапке: профиль, пользователи, помощь, о компании, обновления, выход
class AppMenuButton extends StatelessWidget {
  /// Что нажимать вместо «⋮» (на ПК — имя пользователя и инициалы)
  final Widget? child;

  const AppMenuButton({super.key, this.child});

  PopupMenuItem<String> _item(String value, IconData icon, String text, {Color color = C.ink}) => PopupMenuItem(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color == C.ink ? C.orange : color),
            const SizedBox(width: 12),
            Text(text, style: body(15, color: color)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Меню',
      icon: child == null ? const Icon(Icons.more_vert) : null,
      color: Colors.white,
      position: PopupMenuPosition.under,
      onSelected: (v) {
        switch (v) {
          case 'users':
            Navigator.push(context, MaterialPageRoute(builder: (_) => const UsersScreen()));
          case 'help':
            HelpButton.show(context);
          case 'about':
            showAboutCompany(context);
          case 'update':
            checkForUpdate(context, manual: true);
          case 'logout':
            logout(context);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(auth.name, style: cond(16)),
              Text(auth.isAdmin ? 'Администратор' : 'Мастер', style: body(13, color: C.muted)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        if (auth.isAdmin) _item('users', Icons.group_outlined, 'Пользователи'),
        _item('help', Icons.help_outline, 'Помощь'),
        _item('about', Icons.info_outline, 'О компании'),
        _item('update', Icons.system_update_alt, 'Проверить обновления'),
        const PopupMenuDivider(),
        _item('logout', Icons.logout, 'Выйти', color: C.red),
      ],
      child: child,
    );
  }
}

/// Окно «О компании»
Future<void> showAboutCompany(BuildContext context) async {
  final info = await PackageInfo.fromPlatform();
  if (!context.mounted) return;
  final build = (_buildFromPublishNumber() ?? (int.tryParse(info.buildNumber) ?? 0)) % 1000;
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: C.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppLogo(size: 30),
            const SizedBox(height: 10),
            Text('Система учёта обслуживания и ремонта технического оборудования', style: cond(18)),
            const SizedBox(height: 10),
            Text(
              'Паспорта станков с QR-кодами, электронный журнал ТО и ремонтов, '
              'аналитика простоев и затрат, ИИ-отчёты и рекомендации. '
              'Мастера работают с телефона, руководитель — с компьютера.',
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 14),
            ListenableBuilder(
              listenable: store,
              builder: (_, _) => InfoTable(rows: [
                ('Предприятие', plantName),
                ('Разработчик', 'Коротков Денис Анатольевич'),
                ('Проект', 'Акселератор «БизнесТут»'),
                ('Версия', '${info.version} (сборка $build)'),
              ]),
            ),
            const SizedBox(height: 10),
            Text('© ${DateTime.now().year} ТехЛайт', style: body(12, color: C.muted)),
          ],
        ),
      ),
      actions: [
        if (auth.isAdmin)
          TextButton(
            onPressed: () => _editPlantName(dialog),
            child: Text('Изменить название', style: cond(16, color: C.muted)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text('Закрыть', style: cond(16, color: C.orange)),
        ),
      ],
    ),
  );
}

Future<void> _editPlantName(BuildContext context) async {
  final c = TextEditingController(text: plantName);
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Название предприятия', style: cond(22)),
      content: SizedBox(
        width: 400,
        child: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'ООО «Завод»')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('Сохранить', style: cond(16, color: C.orange))),
      ],
    ),
  );
  c.dispose();
  if (name == null || name.isEmpty || !context.mounted) return;
  try {
    await store.setPlantName(name);
  } catch (e) {
    if (context.mounted) showSoon(context, stockErrorText(e));
  }
}

/// Название предприятия в верхней строке: меняется сразу после правки
class PlantTitle extends StatelessWidget {
  const PlantTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Text(plantName.toUpperCase(), style: caps(size: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

int? _buildFromPublishNumber() => _buildFromPublish > 0 ? _buildFromPublish : null;


/// Пустое состояние: картинка, заголовок, пояснение и (необязательно) кнопка
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 36, color: C.muted),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: cond(22)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(text, textAlign: TextAlign.center, style: body(14, color: C.muted)),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            SizedBox(height: 48, child: OrangeButton(label: actionLabel!, icon: Icons.add, onPressed: onAction!)),
          ],
        ],
      ),
    );
  }
}

/// Кнопка-фильтр с выпадающим списком: «Статус: Все ▾»
class FilterMenu<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  const FilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final current = options.firstWhere((o) => o.$1 == value, orElse: () => options.first);
    final active = value != options.first.$1;

    // Значение пункта — его индекс: PopupMenuButton считает выбор null отменой,
    // и пункт «Все» (null) иначе нельзя было бы выбрать
    return PopupMenuButton<int>(
      tooltip: label,
      onSelected: (i) => onChanged(options[i].$1),
      color: Colors.white,
      itemBuilder: (_) => [
        for (final (i, (v, text)) in options.indexed)
          PopupMenuItem(value: i, child: Text(text, style: body(14, color: v == value ? C.orange : C.ink))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? C.ink : Colors.white,
          borderRadius: BorderRadius.zero,
          border: Border.all(color: active ? C.ink : C.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                '$label: ${current.$2}',
                overflow: TextOverflow.ellipsis,
                style: cond(14, color: active ? Colors.white : C.ink),
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 20, color: active ? Colors.white : C.muted),
          ],
        ),
      ),
    );
  }
}

/// Небольшая кнопка с рамкой (Экспорт, График и т.п.)
class ToolButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const ToolButton({super.key, required this.label, required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: C.ink,
        side: const BorderSide(color: C.line),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      icon: Icon(icon, size: 18, color: C.orange),
      label: Text(label, style: cond(15)),
    );
  }
}
