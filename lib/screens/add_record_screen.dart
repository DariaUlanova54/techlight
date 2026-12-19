part of '../main.dart';

// ============================================================
// НОВАЯ ЗАПИСЬ В ЖУРНАЛ
// ============================================================

/// Позиция склада в форме записи: что и сколько списать
class _StockItem {
  final Part part;
  final TextEditingController qty = TextEditingController(text: '1');

  _StockItem(this.part);
}

class AddRecordScreen extends StatefulWidget {
  final Equipment equipment;
  final WorkType initialType;
  final MaintenanceRecord? record; // задана — экран исправляет эту запись

  const AddRecordScreen({super.key, required this.equipment, this.initialType = WorkType.maintenance, this.record});

  @override
  State<AddRecordScreen> createState() => _AddRecordScreenState();
}

class _AddRecordScreenState extends State<AddRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _parts = TextEditingController();
  final _downtimeHours = TextEditingController();
  final _downtimeMinutes = TextEditingController();
  final _comment = TextEditingController();
  final _partsCost = TextEditingController();
  late WorkType _type = widget.initialType;
  String _unit = workUnits.first;
  DateTime _date = DateTime.now();
  final List<(Uint8List, String)> _photos = []; // новые фото: байты и расширение
  final List<String> _keptPhotos = []; // уже загруженные фото записи (при исправлении)
  final List<_StockItem> _stockItems = []; // новые списания со склада
  bool _costManual = false; // стоимость поправили руками — больше не пересчитываем её сами
  bool _saving = false;
  String? _error;

  bool get _editing => widget.record != null;
  int get _photoCount => _keptPhotos.length + _photos.length;

  /// Простой из полей «часы» и «минуты»; в базе он хранится в часах
  double get _downtime {
    final hours = int.tryParse(_downtimeHours.text.trim()) ?? 0;
    final minutes = int.tryParse(_downtimeMinutes.text.trim()) ?? 0;
    return double.parse((hours + minutes / 60).toStringAsFixed(4));
  }

  @override
  void initState() {
    super.initState();
    final r = widget.record;
    if (r != null) {
      _type = r.type;
      _unit = r.unit.isEmpty ? workUnits.first : r.unit;
      _date = r.date;
      _description.text = r.description;
      _parts.text = r.parts;
      final minutes = (r.downtimeHours * 60).round();
      if (minutes ~/ 60 > 0) _downtimeHours.text = '${minutes ~/ 60}';
      if (minutes % 60 > 0) _downtimeMinutes.text = '${minutes % 60}';
      _partsCost.text = r.partsCost == 0 ? '' : r.partsCost.toStringAsFixed(r.partsCost % 1 == 0 ? 0 : 2);
      _comment.text = r.comment;
      _keptPhotos.addAll(r.photos);
    }
  }

  @override
  void dispose() {
    _description.dispose();
    _parts.dispose();
    _downtimeHours.dispose();
    _downtimeMinutes.dispose();
    _comment.dispose();
    _partsCost.dispose();
    for (final i in _stockItems) {
      i.qty.dispose();
    }
    super.dispose();
  }

  /// Стоимость запчастей: уже выданное по записи + новые позиции по ценам партий
  void _recalcCost() {
    if (_costManual) return;
    final total = _stockItems.fold<double>(
      widget.record?.partsCost ?? 0,
      (s, i) => s + store.fifoCost(i.part, parseNum(i.qty.text) ?? 0),
    );
    _partsCost.text = total == 0 ? '' : total.toStringAsFixed(total % 1 == 0 ? 0 : 2);
  }

  Future<void> _addStockItem() async {
    final p = await pickPartSheet(context);
    if (p == null || !mounted) return;
    if (_stockItems.any((i) => i.part.id == p.id)) {
      showSoon(context, '«${p.name}» уже в списке');
      return;
    }
    setState(() {
      _stockItems.add(_StockItem(p));
      _recalcCost();
    });
  }

  void _removeStockItem(_StockItem item) {
    setState(() {
      _stockItems.remove(item);
      _recalcCost();
    });
    item.qty.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

  Future<void> _addPhotos() async {
    final picked = await pickPhotos(context);
    if (picked.isEmpty || !mounted) return;
    setState(() => _photos.addAll(picked.take(10 - _photoCount)));
  }

  /// Один id на форму: повторное нажатие «Сохранить» после обрыва связи не создаст вторую запись
  late final _newRecordId = uuidV4();

  MaintenanceRecord _newRecord() {
    final folder = 'records/$_newRecordId';
    return MaintenanceRecord(
      id: _newRecordId,
      equipmentId: widget.equipment.id,
      date: _date,
      type: _type,
      unit: _unit,
      description: _description.text.trim(),
      parts: _parts.text.trim(),
      master: currentMaster,
      downtimeHours: _downtime,
      comment: _comment.text.trim(),
      partsCost: _num(_partsCost),
      photos: [for (var i = 0; i < _photos.length; i++) '$folder/${i + 1}.${_photos[i].$2}'],
      createdBy: db.auth.currentUser?.id,
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_stockItems.isNotEmpty) {
      _saveWithStock();
      return;
    }
    if (_editing) {
      _saveEdit();
      return;
    }
    store.addRecord(photoFiles: [for (final p in _photos) p.$1], _newRecord());
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Запись добавлена в журнал')));
  }

  /// Запись со списаниями со склада. Ждём ответа сервера: если детали уже забрали,
  /// ничего не сохранится, а форма останется открытой с понятной ошибкой.
  Future<void> _saveWithStock() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final items = [for (final i in _stockItems) (i.part, parseNum(i.qty.text)!)];
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final old = widget.record;
      if (old != null) {
        final amount = await store.issuePartsForRecord(old.id!, old.equipmentId, items);
        if (!mounted) return;
        _saveEdit(cost: _costManual ? _num(_partsCost) : old.partsCost + amount);
        return;
      }
      await store.addRecordWithParts(
        _newRecord(),
        items,
        manualCost: _costManual ? _num(_partsCost) : null,
        photoFiles: [for (final p in _photos) p.$1],
      );
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Запись добавлена, запчасти списаны со склада')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = stockErrorText(e);
          _saving = false;
        });
      }
    }
  }

  void _saveEdit({double? cost}) {
    final old = widget.record!;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final folder = 'records/${old.id ?? uuidV4()}';
    final newPaths = [for (var i = 0; i < _photos.length; i++) '$folder/$stamp-${i + 1}.${_photos[i].$2}'];
    store.updateRecord(
      old,
      MaintenanceRecord(
        equipmentId: old.equipmentId,
        date: _date,
        type: _type,
        unit: _unit,
        description: _description.text.trim(),
        parts: _parts.text.trim(),
        master: old.master, // исполнитель не меняется
        downtimeHours: _downtime,
        comment: _comment.text.trim(),
        partsCost: cost ?? _num(_partsCost),
        photos: [..._keptPhotos, ...newPaths],
        createdBy: old.createdBy,
      ),
      photoFiles: [for (final p in _photos) p.$1],
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Запись исправлена. Прежняя версия сохранена в истории')));
  }

  /// Блок «Запчасти со склада»: добавить позиции поиском или сканером и указать количество
  Widget _stockBlock() {
    return WhiteBox(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Запчасти со склада', style: cond(17)),
          if (_editing) RecordStockBlock(record: widget.record!, embedded: true),
          for (final item in _stockItems)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.part.name, style: body(15)),
                        Text('На складе: ${fmtQty(store.qtyOf(item.part))} ${item.part.unit}',
                            style: body(12, color: C.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: TextFormField(
                      controller: item.qty,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Кол-во', suffixText: item.part.unit, isDense: true),
                      onChanged: (_) => setState(_recalcCost),
                      validator: (v) {
                        final n = parseNum(v ?? '');
                        if (n == null || n <= 0) return 'Введите число';
                        return n > store.qtyOf(item.part) ? 'Не хватает' : null;
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Убрать',
                    icon: const Icon(Icons.close, color: C.muted),
                    onPressed: () => _removeStockItem(item),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ToolButton(label: 'Добавить со склада', icon: Icons.add, onPressed: _addStockItem),
          ),
        ],
      ),
    );
  }

  String get _commentHint => switch (_type) {
        WorkType.breakdown => 'Причина, обстоятельства поломки',
        WorkType.repair => 'Замечания по ремонту, что проверить позже',
        WorkType.inspection => 'Что заметили при осмотре',
        WorkType.maintenance => 'Замечания по ТО',
      };

  Widget _typeOption(WorkType type) {
    final selected = _type == type;
    final isBreak = type == WorkType.breakdown;
    final bg = selected ? (isBreak ? C.red : C.ink) : Colors.white;
    final fg = selected ? Colors.white : (isBreak ? C.red : C.ink);
    final borderColor = selected || isBreak ? (isBreak ? C.red : C.ink) : C.line;

    return Expanded(
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: borderColor, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.zero,
          onTap: () => setState(() => _type = type),
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(type.icon, size: 20, color: fg),
                const SizedBox(width: 8),
                Text(type.label, style: cond(17, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              DetailTopBar(
                caption: '${_editing ? 'Исправление записи' : 'Новая запись'} · ${widget.equipment.inventoryNumber}',
                icon: Icons.close,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                child: Text(widget.equipment.title, style: cond(27)),
              ),
              const SizedBox(height: 14),
              Text('Вид работ', style: body(13, color: C.muted)),
              const SizedBox(height: 6),
              Row(children: [_typeOption(WorkType.maintenance), const SizedBox(width: 8), _typeOption(WorkType.repair)]),
              const SizedBox(height: 8),
              Row(children: [_typeOption(WorkType.inspection), const SizedBox(width: 8), _typeOption(WorkType.breakdown)]),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _unit,
                decoration: const InputDecoration(labelText: 'Узел'),
                items: [
                  for (final u in {...workUnits, _unit}) DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: (v) => setState(() => _unit = v ?? _unit),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Что сделано *', alignLabelWithHint: true),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Опишите выполненные работы' : null,
              ),
              const SizedBox(height: 12),
              if (store.warehouseReady) ...[
                _stockBlock(),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _parts,
                      decoration: InputDecoration(
                        labelText: store.warehouseReady ? 'Запчасти не со склада' : 'Запчасти и материалы',
                        hintText: 'Масло И-40А, 20 л',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _partsCost,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Стоимость, ₽', hintText: '0'),
                      onChanged: (_) => _costManual = true,
                      validator: (v) =>
                          (v ?? '').trim().isEmpty || _num(_partsCost) > 0 ? null : 'Введите число',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _downtimeHours,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Простой, часы', hintText: '0'),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return null;
                        final n = int.tryParse(t);
                        return n == null || n < 0 ? 'Целое число' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _downtimeMinutes,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'минуты', hintText: '0'),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return null;
                        final n = int.tryParse(t);
                        return n == null || n < 0 || n > 59 ? 'От 0 до 59' : null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DateButton(text: fmtDate(_date), onPressed: _pickDate),
              const SizedBox(height: 12),
              TextFormField(
                controller: _comment,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Комментарий',
                  hintText: _commentHint,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              if (_photoCount > 0) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _keptPhotos)
                      Stack(
                        children: [
                          StoredImage(path: p, size: 96, gallery: _keptPhotos),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: Material(
                              color: Colors.black54,
                              shape: const RoundedRectangleBorder(),
                              child: InkWell(
                                customBorder: const RoundedRectangleBorder(),
                                onTap: () => setState(() => _keptPhotos.remove(p)),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.close, size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    for (var i = 0; i < _photos.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.zero,
                            child: Image.memory(_photos[i].$1, width: 96, height: 96, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: Material(
                              color: Colors.black54,
                              shape: const RoundedRectangleBorder(),
                              child: InkWell(
                                customBorder: const RoundedRectangleBorder(),
                                onTap: () => setState(() => _photos.removeAt(i)),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.close, size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (_photoCount < 10)
                InkWell(
                  onTap: _addPhotos,
                  child: DashedBox(
                    color: C.line,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.photo_camera_outlined, color: C.orange),
                        const SizedBox(width: 10),
                        Text(_photoCount == 0 ? 'Добавить фото' : 'Ещё фото ($_photoCount/10)', style: cond(17)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  style: body(13, color: C.muted),
                  children: [
                    const TextSpan(text: 'Исполнитель: '),
                    TextSpan(text: _editing ? widget.record!.master : currentMaster, style: body(13)),
                    TextSpan(text: _editing ? ' · исправляет $currentMaster' : ' (по входу в систему)'),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: body(14, color: C.red)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 56,
                child: OrangeButton(
                  label: _saving ? 'Сохраняю…' : (_editing ? 'Сохранить исправления' : 'Сохранить запись'),
                  onPressed: _saving ? () {} : _save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

