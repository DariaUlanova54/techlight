part of '../main.dart';

// ============================================================
// КРИТЕРИИ ПАСПОРТА (шаблоны типов оборудования)
// ============================================================

class CriteriaScreen extends StatefulWidget {
  final String? templateId;

  const CriteriaScreen({super.key, this.templateId});

  @override
  State<CriteriaScreen> createState() => _CriteriaScreenState();
}

class _CriteriaScreenState extends State<CriteriaScreen> {
  late String _selected = widget.templateId ?? store.templates.first.id;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _unit = TextEditingController();
  CriterionType _type = CriterionType.number;
  bool _required = false;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _add(EquipmentTemplate t) {
    if (!_formKey.currentState!.validate()) return;
    store.addCriterion(
      t,
      Criterion(_name.text.trim(), type: _type, unit: _unit.text.trim(), required: _required),
    );
    _name.clear();
    _unit.clear();
    setState(() => _required = false);
  }

  Future<void> _newType() async {
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый тип оборудования'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Например: Токарный с ЧПУ'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Создать')),
        ],
      ),
    );
    if (!mounted || title == null || title.isEmpty) return;
    final t = store.addTemplate(title);
    setState(() => _selected = t.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final t = store.templateById(_selected);

        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                const DetailTopBar(caption: 'Настройки · критерии паспорта'),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Шаблоны паспортов', style: cond(30)),
                      const SizedBox(height: 6),
                      Text(
                        'Выберите тип оборудования и задайте, какие данные нужно заполнять в его паспорте.',
                        style: body(14, color: C.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tp in store.templates)
                      SelectChip(
                        label: tp.title,
                        selected: tp.id == _selected,
                        onTap: () => setState(() => _selected = tp.id),
                      ),
                    ActionChip(
                      label: Text('+ Новый тип', style: cond(15, color: C.orange)),
                      backgroundColor: Colors.transparent,
                      side: BorderSide(color: C.orange),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                      onPressed: _newType,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SectionHeader(title: 'Общие критерии', note: 'для всех типов'),
                WhiteBox(
                  child: Column(
                    children: [
                      for (final (name, type, req) in baseCriteria)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                          child: Row(
                            children: [
                              const Icon(Icons.lock_outline, size: 16, color: C.muted),
                              const SizedBox(width: 10),
                              Expanded(child: Text(name, style: body(15))),
                              Text(type, style: body(12, color: C.muted)),
                              SizedBox(
                                width: 64,
                                child: Text(
                                  req ? 'ОБЯЗ.' : 'НЕТ',
                                  textAlign: TextAlign.right,
                                  style: caps(color: req ? C.orangeDark : C.muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SectionHeader(title: 'Критерии типа «${t.title}»', note: '${t.criteria.length} шт.'),
                if (t.criteria.isEmpty)
                  Text('Пока нет критериев — добавьте первый ниже', style: body(14, color: C.muted))
                else
                  WhiteBox(
                    child: Column(
                      children: [
                        for (final c in t.criteria)
                          Container(
                            padding: const EdgeInsets.only(left: 12),
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name, style: body(15)),
                                      Text(c.description, style: body(12, color: C.muted)),
                                    ],
                                  ),
                                ),
                                Checkbox(
                                  value: c.required,
                                  activeColor: C.orange,
                                  onChanged: (v) => store.setRequired(c, v ?? false),
                                ),
                                Text('Обяз.', style: body(13, color: C.muted)),
                                IconButton(
                                  tooltip: 'Удалить критерий',
                                  icon: const Icon(Icons.delete_outline, color: C.muted),
                                  onPressed: () => store.removeCriterion(t, c),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                DashedBox(
                  color: C.orange,
                  padding: const EdgeInsets.all(14),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Новый критерий', style: cond(17)),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _name,
                          decoration: const InputDecoration(labelText: 'Название', hintText: 'Например: Масса'),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Введите название' : null,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<CriterionType>(
                                initialValue: _type,
                                decoration: const InputDecoration(labelText: 'Тип значения'),
                                items: [
                                  for (final ct in CriterionType.values)
                                    DropdownMenuItem(value: ct, child: Text(ct.label)),
                                ],
                                onChanged: (v) => setState(() => _type = v ?? _type),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _unit,
                                decoration: const InputDecoration(labelText: 'Ед. изм.', hintText: 'кг'),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Checkbox(
                              value: _required,
                              activeColor: C.orange,
                              onChanged: (v) => setState(() => _required = v ?? false),
                            ),
                            Text('Обязательно для заполнения', style: body(14)),
                          ],
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            foregroundColor: C.orange,
                            side: BorderSide(color: C.orange),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                          ),
                          onPressed: () => _add(t),
                          child: Text('+ Добавить критерий', style: cond(16, color: C.orange)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 54,
                  child: OrangeButton(label: 'Готово', onPressed: () => Navigator.pop(context)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

