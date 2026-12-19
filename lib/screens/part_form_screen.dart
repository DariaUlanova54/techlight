part of '../main.dart';

// ============================================================
// НОВАЯ ПОЗИЦИЯ СКЛАДА И РЕДАКТИРОВАНИЕ (только администратор)
// Остатка здесь нет: он появляется только из движений.
// ============================================================

const partUnits = ['шт', 'л', 'кг', 'м'];

class PartFormScreen extends StatefulWidget {
  final Part? part; // задана — форма редактирует эту позицию

  const PartFormScreen({super.key, this.part});

  @override
  State<PartFormScreen> createState() => _PartFormScreenState();
}

class _PartFormScreenState extends State<PartFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.part?.name ?? '');
  late final _article = TextEditingController(text: widget.part?.article ?? '');
  late final _category = TextEditingController(text: widget.part?.category ?? '');
  late final _location = TextEditingController(text: widget.part?.location ?? '');
  late final _minQty = TextEditingController(
    text: (widget.part?.minQty ?? 0) > 0 ? fmtQty(widget.part!.minQty) : '',
  );
  late String _unit = widget.part?.unit ?? partUnits.first;
  late final Set<String> _equipmentIds = {if (widget.part != null) ...store.equipmentIdsFor(widget.part!)};
  (Uint8List, String)? _photo; // новое фото: байты и расширение

  bool get _editing => widget.part != null;

  @override
  void dispose() {
    for (final c in [_name, _article, _category, _location, _minQty]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await pickPhotos(context);
    if (picked.isNotEmpty && mounted) setState(() => _photo = picked.first);
  }

  String? _validateArticle(String? v) {
    final a = (v ?? '').trim().toLowerCase();
    if (a.isEmpty) return null;
    final taken = store.parts.any((p) => p.id != widget.part?.id && p.article.toLowerCase() == a);
    return taken ? 'Позиция с таким артикулом уже есть' : null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final id = widget.part?.id ?? store.newId();
    final photo = _photo;
    final path = photo == null ? widget.part?.photoPath ?? '' : 'parts/$id/${uuidV4()}.${photo.$2}';
    final part = Part(
      id: id,
      name: _name.text.trim(),
      article: _article.text.trim(),
      unit: _unit,
      category: _category.text.trim(),
      location: _location.text.trim(),
      minQty: parseNum(_minQty.text) ?? 0,
      lastPrice: widget.part?.lastPrice ?? 0,
      photoPath: path,
    );
    store.savePart(part, _equipmentIds, photo: photo == null ? null : (photo.$1, path));
    if (_editing) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Позиция сохранена')));
      return;
    }
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PartScreen(partId: id)));
  }

  @override
  Widget build(BuildContext context) {
    final equipment = [...store.equipment]..sort((a, b) => a.inventoryNumber.compareTo(b.inventoryNumber));
    final savedPhoto = widget.part?.photoPath ?? '';

    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              DetailTopBar(caption: _editing ? 'Редактирование позиции' : 'Новая позиция склада', icon: Icons.close),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                child: Text(_editing ? 'Редактировать позицию' : 'Добавить позицию', style: cond(30)),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Название *', hintText: 'Подшипник 6205'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Обязательное поле' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _article,
                decoration: const InputDecoration(labelText: 'Артикул / каталожный номер'),
                validator: _validateArticle,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: const InputDecoration(labelText: 'Единица'),
                      items: [for (final u in {...partUnits, _unit}) DropdownMenuItem(value: u, child: Text(u))],
                      onChanged: (v) => setState(() => _unit = v ?? _unit),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _minQty,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Минимальный остаток', hintText: '0'),
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) return null;
                        final n = parseNum(v!);
                        return n == null || n < 0 ? 'Введите число' : null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _category,
                decoration: const InputDecoration(labelText: 'Категория', hintText: 'Подшипники'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _location,
                decoration: const InputDecoration(labelText: 'Место', hintText: 'Склад 1, стеллаж 3, полка 2'),
              ),
              const SectionTitle('Фото'),
              Row(
                children: [
                  if (_photo != null)
                    ClipRRect(
                      borderRadius: BorderRadius.zero,
                      child: Image.memory(_photo!.$1, width: 96, height: 96, fit: BoxFit.cover),
                    )
                  else if (savedPhoto.isNotEmpty)
                    StoredImage(path: savedPhoto, size: 96),
                  if (_photo != null || savedPhoto.isNotEmpty) const SizedBox(width: 10),
                  ToolButton(
                    label: _photo != null || savedPhoto.isNotEmpty ? 'Заменить' : 'Добавить фото',
                    icon: Icons.photo_camera_outlined,
                    onPressed: _pickPhoto,
                  ),
                ],
              ),
              const SectionTitle('Подходящие станки'),
              if (equipment.isEmpty)
                Text('Оборудование ещё не добавлено', style: body(14, color: C.muted))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in equipment)
                      SelectChip(
                        label: '${e.inventoryNumber} · ${e.title}',
                        selected: _equipmentIds.contains(e.id),
                        onTap: () => setState(() {
                          if (!_equipmentIds.remove(e.id)) _equipmentIds.add(e.id);
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 20),
              SizedBox(
                height: 56,
                child: OrangeButton(
                  label: _editing ? 'Сохранить изменения' : 'Создать позицию',
                  icon: Icons.check,
                  onPressed: _save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
