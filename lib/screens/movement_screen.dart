part of '../main.dart';

// ============================================================
// ДВИЖЕНИЕ ПО СКЛАДУ: приход, выдача, возврат, брак, корректировка.
// Форма ждёт ответа сервера: если детали уже забрали, она останется открытой с ошибкой.
// ============================================================

class MovementScreen extends StatefulWidget {
  final MovementType type;
  final Part? part; // не задана — позицию выбирают в форме

  const MovementScreen({super.key, required this.type, this.part});

  @override
  State<MovementScreen> createState() => _MovementScreenState();
}

class _MovementScreenState extends State<MovementScreen> {
  static const _maxPhotos = 5;

  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _supplier = TextEditingController();
  final _docNo = TextEditingController();
  final _reason = TextEditingController();
  late Part? _part = widget.part;
  String? _equipmentId;
  final List<(Uint8List, String)> _photos = [];
  bool _saving = false;
  String? _error;

  MovementType get _type => widget.type;
  bool get _isAdjust => _type == MovementType.adjust;
  bool get _hasPrice => _type == MovementType.receipt || _isAdjust;
  bool get _hasPhotos => _type == MovementType.receipt || _type == MovementType.writeoff;
  bool get _reasonRequired => _type == MovementType.writeoff || _isAdjust;
  bool get _outgoing => _type == MovementType.issue || _type == MovementType.writeoff;

  String get _title => switch (_type) {
        MovementType.receipt => 'Приход',
        MovementType.issue => 'Выдать на ремонт',
        MovementType.returned => 'Вернуть на склад',
        MovementType.writeoff => 'Списать брак',
        MovementType.adjust => 'Корректировка',
      };

  @override
  void initState() {
    super.initState();
    _fillPrice();
  }

  @override
  void dispose() {
    for (final c in [_qty, _price, _supplier, _docNo, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillPrice() {
    final p = _part;
    if (p != null && _type == MovementType.receipt && p.lastPrice > 0) {
      _price.text = fmtQty(p.lastPrice);
    }
  }

  Future<void> _pickPart() async {
    final p = await pickPartSheet(context);
    if (p == null || !mounted) return;
    setState(() {
      _part = p;
      _fillPrice();
    });
  }

  Future<void> _addPhotos() async {
    final picked = await pickPhotos(context);
    if (picked.isEmpty || !mounted) return;
    setState(() => _photos.addAll(picked.take(_maxPhotos - _photos.length)));
  }

  String? _validateQty(String? v) {
    final n = parseNum(v ?? '');
    if (_isAdjust) {
      if (n == null || n < 0) return 'Введите фактический остаток';
      final p = _part;
      return p != null && n == store.qtyOf(p) ? 'Совпадает с текущим остатком' : null;
    }
    if (n == null || n <= 0) return 'Введите количество';
    final p = _part;
    if (_outgoing && p != null && n > store.qtyOf(p)) {
      return 'На складе только ${fmtQty(store.qtyOf(p))} ${p.unit}';
    }
    return null;
  }

  Future<void> _save() async {
    final p = _part;
    if (p == null) {
      setState(() => _error = 'Выберите позицию');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final entered = parseNum(_qty.text)!;
      await store.applyMovement(
        p,
        _type,
        _isAdjust ? entered - store.qtyOf(p) : entered,
        price: _hasPrice ? parseNum(_price.text) : null,
        equipmentId: _equipmentId,
        docNo: _docNo.text,
        supplier: _supplier.text,
        reason: _reason.text,
        photos: _photos,
      );
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text('${_type.label}: ${p.name}')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = stockErrorText(e);
          _saving = false;
        });
      }
    }
  }

  Widget _partTile() {
    final p = _part;
    return WhiteBox(
      child: InkWell(
        hoverColor: C.hover,
        onTap: widget.part == null ? _pickPart : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.inventory_2_outlined, color: C.orange),
              const SizedBox(width: 12),
              Expanded(
                child: p == null
                    ? Text('Выбрать позицию (поиск или сканер)', style: cond(16))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name, style: cond(18)),
                          Text('На складе: ${fmtQty(store.qtyOf(p))} ${p.unit}', style: body(13, color: C.muted)),
                        ],
                      ),
              ),
              if (widget.part == null) const Icon(Icons.chevron_right, color: C.muted),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _part;
    final unit = p?.unit ?? '';
    final equipment = [...store.equipment]..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));

    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              DetailTopBar(caption: 'Склад · ${_type.label.toLowerCase()}', icon: Icons.close),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                child: Text(_title, style: cond(30)),
              ),
              const SizedBox(height: 14),
              _partTile(),
              const SizedBox(height: 12),
              TextFormField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _isAdjust ? 'Фактический остаток *' : 'Количество *',
                  suffixText: unit,
                ),
                validator: _validateQty,
              ),
              if (_hasPrice) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _isAdjust ? 'Цена за единицу (для излишка)' : 'Цена за единицу *',
                    suffixText: '₽',
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return _isAdjust ? null : 'Введите цену';
                    final n = parseNum(v!);
                    return n == null || n < 0 ? 'Введите число' : null;
                  },
                ),
              ],
              if (_type == MovementType.receipt) ...[
                const SizedBox(height: 12),
                TextFormField(controller: _supplier, decoration: const InputDecoration(labelText: 'Поставщик')),
                const SizedBox(height: 12),
                TextFormField(controller: _docNo, decoration: const InputDecoration(labelText: 'Номер накладной')),
              ],
              if (_type == MovementType.issue) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _equipmentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Станок'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Не указан')),
                    for (final e in equipment)
                      DropdownMenuItem(
                        value: e.id,
                        child: Text('${e.inventoryNumber} · ${e.title}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _equipmentId = v),
                ),
              ],
              if (_type != MovementType.receipt) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reason,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: _reasonRequired ? 'Причина *' : 'Комментарий',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => _reasonRequired && (v ?? '').trim().isEmpty ? 'Укажите причину' : null,
                ),
              ],
              if (_hasPhotos) ...[
                const SizedBox(height: 12),
                if (_photos.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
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
                if (_photos.length < _maxPhotos)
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
                          Text(_type == MovementType.receipt ? 'Фото накладной' : 'Фото брака', style: cond(17)),
                        ],
                      ),
                    ),
                  ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: body(14, color: C.red)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 56,
                child: OrangeButton(
                  label: _saving ? 'Сохраняю…' : 'Сохранить',
                  icon: _type.icon,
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
