part of '../main.dart';

// ============================================================
// ЧЕК-ЛИСТЫ ОСМОТРОВ И ОБХОДОВ: слесарь проходит пункты на телефоне,
// на ПК видны сохранённые ответы.
// ============================================================

/// Выбор станка: поиск по списку или сканер
Future<Equipment?> pickEquipmentSheet(BuildContext context) {
  var query = '';
  return showModalBottomSheet<Equipment>(
    context: context,
    backgroundColor: C.bg,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) {
        final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
        final list = store.equipment.where((e) => words.every('${e.title} ${e.inventoryNumber}'.toLowerCase().contains)).toList()
          ..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: const InputDecoration(hintText: 'Название или инв. номер', prefixIcon: Icon(Icons.search), isDense: true),
                          onChanged: (v) => setSheet(() => query = v.trim()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SquareIconButton(
                        icon: Icons.qr_code_scanner,
                        tooltip: 'Сканировать QR станка',
                        filled: true,
                        onPressed: () async {
                          final e = await Navigator.push<Equipment>(
                            sheet,
                            MaterialPageRoute(builder: (_) => const ScanScreen(pickEquipment: true)),
                          );
                          if (e != null && sheet.mounted) Navigator.pop(sheet, e);
                        },
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final e in list)
                        ListTile(
                          title: Text(e.title, style: body(15)),
                          subtitle: Text('${e.inventoryNumber} · ${e.workshop}', style: body(13, color: C.muted)),
                          onTap: () => Navigator.pop(sheet, e),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class ChecklistsPage extends StatelessWidget {
  const ChecklistsPage({super.key});

  Future<void> _start(BuildContext context) async {
    if (store.checklistTemplates.isEmpty) {
      showSoon(context, 'Нет шаблонов чек-листов. Их добавляет администратор');
      return;
    }
    final e = await pickEquipmentSheet(context);
    if (e == null || !context.mounted) return;
    var t = store.checklistTemplates.first;
    if (store.checklistTemplates.length > 1) {
      final picked = await showDialog<ChecklistTemplate>(
        context: context,
        builder: (ctx) => SimpleDialog(
          backgroundColor: Colors.white,
          title: Text('Какой чек-лист?', style: cond(20)),
          children: [
            for (final x in store.checklistTemplates)
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, x), child: Text(x.title, style: body(15))),
          ],
        ),
      );
      if (picked == null || !context.mounted) return;
      t = picked;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChecklistRunScreen(equipment: e, template: t)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final runs = store.checklistRuns;
        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(
              title: 'Обходы',
              note: '${runs.length} зап.',
              trailing: auth.isAdmin && store.opsReady
                  ? ToolButton(
                      label: 'Шаблоны',
                      icon: Icons.checklist,
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChecklistTemplatesScreen())),
                    )
                  : null,
            ),
            if (!store.opsReady)
              opsNotReady
            else ...[
              // чек-лист заполняется только на телефоне, у станка
              if (!isPcUi) ...[
                const SizedBox(height: 14),
                SizedBox(height: 48, child: OrangeButton(label: 'Начать обход', icon: Icons.checklist, onPressed: () => _start(context))),
              ],
              const SizedBox(height: 14),
              if (runs.isEmpty)
                const EmptyState(
                  icon: Icons.checklist,
                  title: 'Обходов пока нет',
                  text: 'Чек-лист проходят в приложении на телефоне. Здесь появятся сохранённые ответы.',
                )
              else
                WhiteBox(
                  child: Column(
                    children: [
                      for (final r in runs)
                        InkWell(
                          hoverColor: C.hover,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChecklistResultScreen(run: r))),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(store.tryById(r.equipmentId ?? '')?.title ?? 'Станок удалён', style: body(14)),
                                      Text(
                                        '${fmtDate(r.createdAt)} ${two(r.createdAt.hour)}:${two(r.createdAt.minute)} · ${r.author} · ${r.title}',
                                        style: body(12, color: C.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  r.defects == 0 ? 'Без замечаний' : 'Замечаний: ${r.defects}',
                                  style: body(13, color: r.defects == 0 ? C.green : C.red),
                                ),
                              ],
                            ),
                          ),
                        ),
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

/// Прохождение чек-листа: каждый пункт — норма или замечание
class ChecklistRunScreen extends StatefulWidget {
  final Equipment equipment;
  final ChecklistTemplate template;

  const ChecklistRunScreen({super.key, required this.equipment, required this.template});

  @override
  State<ChecklistRunScreen> createState() => _ChecklistRunScreenState();
}

class _ChecklistRunScreenState extends State<ChecklistRunScreen> {
  late final List<bool?> _answers = List.filled(widget.template.items.length, null);
  late final List<TextEditingController> _notes = [for (final _ in widget.template.items) TextEditingController()];
  bool _saving = false;
  String? _error;
  late final _runId = uuidV4(); // повторное сохранение после обрыва связи не создаст второй обход

  @override
  void dispose() {
    for (final c in _notes) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_answers.contains(null)) {
      setState(() => _error = 'Отметьте все пункты');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await store.saveChecklistRun(_runId, widget.equipment, widget.template.title, [
        for (var i = 0; i < _answers.length; i++)
          ChecklistAnswer(widget.template.items[i], _answers[i]!, _notes[i].text.trim()),
      ]);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Обход сохранён')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = stockErrorText(e);
          _saving = false;
        });
      }
    }
  }

  Widget _choice(int i, bool value, IconData icon, Color color) {
    final selected = _answers[i] == value;
    return Material(
      color: selected ? color : Colors.white,
      shape: RoundedRectangleBorder(side: BorderSide(color: selected ? color : C.line)),
      child: InkWell(
        onTap: () => setState(() => _answers[i] = value),
        child: SizedBox(width: 56, height: 44, child: Icon(icon, color: selected ? Colors.white : color)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.template.items;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            DetailTopBar(caption: widget.template.title, icon: Icons.close),
            const SizedBox(height: 12),
            Text(widget.equipment.title, style: cond(27)),
            Text('Инв. № ${widget.equipment.inventoryNumber}', style: body(13, color: C.muted)),
            const SizedBox(height: 14),
            WhiteBox(
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(items[i], style: body(15))),
                              _choice(i, true, Icons.check, C.green),
                              const SizedBox(width: 8),
                              _choice(i, false, Icons.close, C.red),
                            ],
                          ),
                          if (_answers[i] == false) ...[
                            const SizedBox(height: 8),
                            TextField(controller: _notes[i], decoration: const InputDecoration(hintText: 'Что не так', isDense: true)),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: body(14, color: C.red)),
            ],
            const SizedBox(height: 20),
            SizedBox(height: 52, child: OrangeButton(label: _saving ? 'Сохраняю…' : 'Сохранить обход', onPressed: _saving ? () {} : _save)),
          ],
        ),
      ),
    );
  }
}

/// Сохранённые ответы обхода
class ChecklistResultScreen extends StatelessWidget {
  final ChecklistRun run;

  const ChecklistResultScreen({super.key, required this.run});

  @override
  Widget build(BuildContext context) {
    final r = run;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: pagePadding(context),
          children: [
            DetailTopBar(caption: 'Обход · ${r.title}'),
            const SizedBox(height: 12),
            Text(store.tryById(r.equipmentId ?? '')?.title ?? 'Станок удалён', style: cond(27)),
            Text('${fmtDate(r.createdAt)} ${two(r.createdAt.hour)}:${two(r.createdAt.minute)} · ${r.author}', style: body(13, color: C.muted)),
            const SizedBox(height: 14),
            WhiteBox(
              child: Column(
                children: [
                  for (final a in r.answers)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(a.ok ? Icons.check : Icons.close, size: 20, color: a.ok ? C.green : C.red),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.name, style: body(14)),
                                if (a.note.isNotEmpty) Text(a.note, style: body(13, color: C.muted)),
                              ],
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
      ),
    );
  }
}

/// Шаблоны чек-листов (администратор)
class ChecklistTemplatesScreen extends StatelessWidget {
  const ChecklistTemplatesScreen({super.key});

  Future<void> _edit(BuildContext context, [ChecklistTemplate? t]) async {
    final title = TextEditingController(text: t?.title ?? '');
    final items = TextEditingController(text: t?.items.join('\n') ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t == null ? 'Новый чек-лист' : 'Чек-лист', style: cond(22)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Название')),
              const SizedBox(height: 12),
              TextField(
                controller: items,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(labelText: 'Пункты, каждый с новой строки', alignLabelWithHint: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Сохранить', style: cond(16, color: C.orange))),
        ],
      ),
    );
    final lines = items.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (ok == true && title.text.trim().isNotEmpty && lines.isNotEmpty) {
      store.saveChecklistTemplate(ChecklistTemplate(id: t?.id ?? store.newId(), title: title.text.trim(), items: lines));
    }
    title.dispose();
    items.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(
            padding: pagePadding(context),
            children: [
              DetailTopBar(
                caption: 'Шаблоны чек-листов',
                trailing: SizedBox(height: 38, child: OrangeButton(label: 'Добавить', icon: Icons.add, onPressed: () => _edit(context))),
              ),
              const SizedBox(height: 14),
              WhiteBox(
                child: Column(
                  children: [
                    for (final t in store.checklistTemplates)
                      ListTile(
                        title: Text(t.title, style: body(15)),
                        subtitle: Text(t.items.join(' · '), style: body(13, color: C.muted)),
                        onTap: () => _edit(context, t),
                        trailing: IconButton(
                          tooltip: 'Удалить',
                          icon: const Icon(Icons.delete_outline, color: C.muted),
                          onPressed: () => store.deleteChecklistTemplate(t),
                        ),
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
