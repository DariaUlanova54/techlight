part of '../main.dart';

// ============================================================
// НОВЫЙ ПАСПОРТ (добавление оборудования)
// ============================================================

class AddPassportScreen extends StatefulWidget {
  /// Если задано — форма редактирует этот паспорт, иначе создаёт новый
  final Equipment? equipment;

  const AddPassportScreen({super.key, this.equipment});

  @override
  State<AddPassportScreen> createState() => _AddPassportScreenState();
}

class _AddPassportScreenState extends State<AddPassportScreen> {
  final _formKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _model = TextEditingController();
  final _inventory = TextEditingController();
  final _workshop = TextEditingController();
  final _manufacturer = TextEditingController();
  final _serial = TextEditingController();
  final _year = TextEditingController();
  final _location = TextEditingController();
  final _responsible = TextEditingController();

  /// Поля критериев выбранного типа: название критерия → поле ввода
  final Map<String, TextEditingController> _criteria = {};

  late String _templateId;
  late int _interval;
  DateTime? _lastService;

  bool get _editing => widget.equipment != null;

  @override
  void initState() {
    super.initState();
    final e = widget.equipment;
    if (e != null) {
      _templateId = store.templateById(e.templateId).id;
      _interval = e.intervalDays;
      _name.text = e.name;
      _model.text = e.model;
      _inventory.text = e.inventoryNumber;
      _workshop.text = e.workshop;
      _manufacturer.text = e.manufacturer;
      _serial.text = e.serialNumber;
      _year.text = e.year?.toString() ?? '';
      _location.text = e.location;
      _responsible.text = e.responsible;
      _syncCriteria();
      e.values.forEach((k, v) => _criteria[k]?.text = v);
      return;
    }
    final t = store.templates.first;
    _templateId = t.id;
    _interval = t.intervalDays;
    _name.text = t.defaultName;
    _syncCriteria();
  }

  @override
  void dispose() {
    for (final c in [_name, _model, _inventory, _workshop, _manufacturer, _serial, _year, _location, _responsible]) {
      c.dispose();
    }
    for (final c in _criteria.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Создаёт поля для критериев текущего типа и убирает лишние
  void _syncCriteria() {
    final names = store.templateById(_templateId).criteria.map((c) => c.name).toSet();
    for (final n in names) {
      _criteria.putIfAbsent(n, () => TextEditingController());
    }
    final removed = _criteria.keys.where((k) => !names.contains(k)).toList();
    for (final k in removed) {
      _criteria.remove(k)?.dispose();
    }
  }

  void _onTemplateChanged(String? id) {
    if (id == null) return;
    final old = store.templateById(_templateId);
    final t = store.templateById(id);
    setState(() {
      if (_name.text.isEmpty || _name.text == old.defaultName) _name.text = t.defaultName;
      _interval = t.intervalDays;
      _templateId = id;
      _syncCriteria();
    });
  }

  Future<void> _openCriteria() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CriteriaScreen(templateId: _templateId)),
    );
    if (mounted) setState(_syncCriteria);
  }

  Future<void> _pickLastService() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _lastService ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _lastService = picked);
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Обязательное поле' : null;

  String? _validateYear(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final y = int.tryParse(v.trim());
    if (y == null || y < 1900 || y > DateTime.now().year) return 'Неверный год';
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final values = <String, String>{};
    _criteria.forEach((name, c) {
      if (c.text.trim().isNotEmpty) values[name] = c.text.trim();
    });

    final old = widget.equipment;
    final e = Equipment(
      id: old?.id ?? store.newId(),
      templateId: _templateId,
      name: _name.text.trim(),
      model: _model.text.trim(),
      inventoryNumber: _inventory.text.trim(),
      workshop: _workshop.text.trim(),
      manufacturer: _manufacturer.text.trim(),
      serialNumber: _serial.text.trim(),
      year: int.tryParse(_year.text.trim()),
      location: _location.text.trim(),
      responsible: _responsible.text.trim(),
      intervalDays: _interval,
      values: values,
      state: old?.state ?? EquipmentState.working,
      documents: old?.documents,
    );

    if (old != null) {
      store.updateEquipment(e);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Паспорт сохранён')));
      return;
    }

    store.addEquipment(e);

    if (_lastService != null) {
      store.addRecord(MaintenanceRecord(
        equipmentId: e.id,
        date: _lastService!,
        type: WorkType.maintenance,
        description: 'Последнее ТО (перенесено при заведении паспорта)',
      ));
    }

    // Закрываем форму и сразу открываем созданный паспорт
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => PassportScreen(equipmentId: e.id)),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool required = false,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: required ? '$label *' : label, hintText: hint),
        validator: validator ?? (required ? _required : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = store.templateById(_templateId);

    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              DetailTopBar(caption: _editing ? 'Паспорт № ${widget.equipment!.inventoryNumber}' : 'Новый паспорт оборудования', icon: Icons.close),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                child: Text(_editing ? 'Редактировать оборудование' : 'Добавить оборудование', style: cond(30)),
              ),
              const SizedBox(height: 14),
              WhiteBox(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _templateId,
                      decoration: const InputDecoration(labelText: 'Тип оборудования (шаблон паспорта)'),
                      items: [
                        for (final tp in store.templates) DropdownMenuItem(value: tp.id, child: Text(tp.title)),
                      ],
                      onChanged: _onTemplateChanged,
                    ),
                    const SizedBox(height: 8),
                    Text('Шаблон подставит нужные поля и периодичность ТО.', style: body(12, color: C.muted)),
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: _openCriteria,
                      child: Text('Настроить критерии паспорта →', style: cond(15, color: C.orange)),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Основное'),
              _field(_name, 'Наименование', required: true, hint: 'Токарный станок'),
              _field(_model, 'Модель', required: true, hint: '16К20'),
              _field(_inventory, 'Инвентарный номер', required: true, hint: 'ИН-005'),
              _field(_workshop, 'Цех', required: true, hint: 'Цех №1'),
              const SectionTitle('Общие сведения'),
              _field(_manufacturer, 'Изготовитель'),
              _field(_serial, 'Заводской номер'),
              _field(_year, 'Год выпуска', keyboard: TextInputType.number, validator: _validateYear),
              _field(_location, 'Место установки', hint: 'Участок 4'),
              _field(_responsible, 'Ответственный', hint: 'Петров А.С.'),
              if (t.criteria.isNotEmpty) ...[
                SectionTitle('Критерии типа «${t.title}»'),
                for (final c in t.criteria)
                  _field(
                    _criteria[c.name]!,
                    c.label,
                    required: c.required,
                    hint: c.type == CriterionType.date ? 'дд.мм.гггг' : null,
                    keyboard: c.type == CriterionType.number
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : null,
                  ),
              ],
              const SectionTitle('Обслуживание'),
              DropdownButtonFormField<int>(
                key: ValueKey(_interval), // обновить поле при смене шаблона
                initialValue: serviceIntervals.containsKey(_interval) ? _interval : 180,
                decoration: const InputDecoration(labelText: 'Периодичность планового ТО'),
                items: [
                  for (final x in serviceIntervals.entries) DropdownMenuItem(value: x.key, child: Text(x.value)),
                ],
                onChanged: (v) => setState(() => _interval = v ?? _interval),
              ),
              const SizedBox(height: 12),
              if (!_editing) DateButton(
                text: _lastService == null
                    ? 'Дата последнего ТО (если было)'
                    : 'Последнее ТО: ${fmtDate(_lastService!)}',
                onPressed: _pickLastService,
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 56,
                child: _editing
                    ? OrangeButton(label: 'Сохранить изменения', icon: Icons.check, onPressed: _save)
                    : OrangeButton(label: 'Создать паспорт и QR-код', icon: Icons.qr_code_2, onPressed: _save),
              ),
              if (_editing) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: C.red,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: C.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                    ),
                    onPressed: () => deleteEquipmentWithConfirm(context, widget.equipment!, closePassport: true),
                    icon: const Icon(Icons.delete_outline),
                    label: Text('Удалить оборудование', style: cond(17, color: C.red)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


/// Открывает форму редактирования паспорта
void editEquipment(BuildContext context, Equipment e) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => AddPassportScreen(equipment: e)));
}

/// Спрашивает подтверждение и удаляет оборудование.
/// closePassport — вернуться к списку (если удаляем из паспорта или формы).
Future<void> deleteEquipmentWithConfirm(BuildContext context, Equipment e, {bool closePassport = false}) async {
  final count = store.recordsFor(e.id).length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: C.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      title: Text('Удалить оборудование?', style: cond(24)),
      content: Text(
        '«${e.title}» (инв. № ${e.inventoryNumber}) будет удалено вместе с '
        '${count > 0 ? '$count записями журнала и ' : ''}документами. Отменить это нельзя.',
        style: body(15),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text('Отмена', style: cond(16, color: C.muted)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.red),
          onPressed: () => Navigator.pop(dialog, true),
          child: Text('Удалить', style: cond(16, color: Colors.white)),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (closePassport) Navigator.of(context).popUntil((r) => r.isFirst);
  store.deleteEquipment(e);
  messenger.showSnackBar(SnackBar(content: Text('«${e.title}» удалено')));
}
