part of '../main.dart';

// ============================================================
// ЗАКУПКИ: заявки на запчасти и справочник поставщиков
// ============================================================

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  bool _suppliers = false;

  void _newRequest() => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseFormScreen()));

  Future<void> _setStatus(PurchaseRequest p) async {
    final next = await showDialog<PurchaseStatus>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: Colors.white,
        title: Text('Заявка № ${p.number}', style: cond(20)),
        children: [
          for (final s in PurchaseStatus.values)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, s), child: Text(s.label, style: body(15))),
        ],
      ),
    );
    if (next == null || next == p.status || !mounted) return;
    store.setPurchaseStatus(p, next);
    final part = p.partId == null ? null : store.tryPartById(p.partId!);
    // получено на склад — сразу оформляем приход
    if (next == PurchaseStatus.received && part != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => MovementScreen(type: MovementType.receipt, part: part)));
    }
  }

  Future<void> _editSupplier([Supplier? s]) async {
    final name = TextEditingController(text: s?.name ?? '');
    final contact = TextEditingController(text: s?.contact ?? '');
    final phone = TextEditingController(text: s?.phone ?? '');
    final email = TextEditingController(text: s?.email ?? '');
    final note = TextEditingController(text: s?.note ?? '');
    final fields = [(name, 'Название *'), (contact, 'Контактное лицо'), (phone, 'Телефон'), (email, 'Почта'), (note, 'Что поставляет')];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s == null ? 'Новый поставщик' : 'Поставщик', style: cond(22)),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (c, label) in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(controller: c, decoration: InputDecoration(labelText: label)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Сохранить', style: cond(16, color: C.orange))),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      store.saveSupplier(Supplier(
        id: s?.id ?? store.newId(),
        name: name.text.trim(),
        contact: contact.text.trim(),
        phone: phone.text.trim(),
        email: email.text.trim(),
        note: note.text.trim(),
      ));
    }
    for (final (c, _) in fields) {
      c.dispose();
    }
  }

  Widget _requests() {
    final list = store.purchases;
    if (list.isEmpty) {
      return const EmptyState(
        icon: Icons.shopping_cart_outlined,
        title: 'Заявок пока нет',
        text: 'Создайте заявку здесь или на складе из списка «Нужно заказать».',
      );
    }
    return WhiteBox(
      child: Column(
        children: [
          for (final p in list)
            InkWell(
              hoverColor: C.hover,
              onTap: auth.isAdmin ? () => _setStatus(p) : null,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('№ ${p.number} · ${p.itemName}', style: body(14)),
                          Text(
                            [
                              '${fmtQty(p.qty)} ${p.unit}',
                              store.tryPurchaseSupplier(p.supplierId)?.name ?? '',
                              fmtDate(p.createdAt),
                              p.author,
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: body(12, color: C.muted),
                          ),
                          if (p.comment.isNotEmpty) Text(p.comment, style: body(12, color: C.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(p.status.label, style: body(13, color: p.status.color)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _supplierList() {
    if (store.suppliers.isEmpty) {
      return const EmptyState(icon: Icons.local_shipping_outlined, title: 'Поставщиков пока нет', text: 'Их добавляет администратор.');
    }
    return WhiteBox(
      child: Column(
        children: [
          for (final s in store.suppliers)
            ListTile(
              onTap: auth.isAdmin ? () => _editSupplier(s) : null,
              title: Text(s.name, style: body(15)),
              subtitle: Text(
                [s.contact, s.phone, s.email, s.note].where((x) => x.isNotEmpty).join(' · '),
                style: body(13, color: C.muted),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: pagePadding(context),
        children: [
          PageHeader(
            title: 'Закупки',
            trailing: !store.opsReady
                ? null
                : _suppliers
                    ? (auth.isAdmin
                        ? SizedBox(height: 38, child: OrangeButton(label: 'Поставщик', icon: Icons.add, onPressed: () => _editSupplier()))
                        : null)
                    : SizedBox(height: 38, child: OrangeButton(label: 'Заявка', icon: Icons.add, onPressed: _newRequest)),
          ),
          if (!store.opsReady)
            opsNotReady
          else ...[
            const SizedBox(height: 14),
            Row(
              children: [
                SelectChip(label: 'Заявки', selected: !_suppliers, onTap: () => setState(() => _suppliers = false)),
                const SizedBox(width: 6),
                SelectChip(label: 'Поставщики', selected: _suppliers, onTap: () => setState(() => _suppliers = true)),
              ],
            ),
            const SizedBox(height: 14),
            if (_suppliers) _supplierList() else _requests(),
          ],
        ],
      ),
    );
  }
}

class PurchaseFormScreen extends StatefulWidget {
  const PurchaseFormScreen({super.key});

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _qty = TextEditingController();
  final _comment = TextEditingController();
  Part? _part;
  String? _supplierId;
  String _unit = partUnits.first;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _pickPart() async {
    final p = await pickPartSheet(context);
    if (p == null || !mounted) return;
    setState(() {
      _part = p;
      _name.text = p.name;
      _unit = p.unit;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await store.addPurchase(
        itemName: _name.text.trim(),
        qty: parseNum(_qty.text)!,
        unit: _unit,
        partId: _part?.id,
        supplierId: _supplierId,
        comment: _comment.text.trim(),
      );
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Заявка создана')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = stockErrorText(e);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: pagePadding(context),
            children: [
              const DetailTopBar(caption: 'Новая заявка на закупку', icon: Icons.close),
              const SizedBox(height: 14),
              if (store.warehouseReady) ...[
                ToolButton(label: _part == null ? 'Выбрать позицию со склада' : 'Склад: ${_part!.name}', icon: Icons.inventory_2_outlined, onPressed: _pickPart),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Что купить *'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Обязательное поле' : null,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _qty,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Количество *'),
                      validator: (v) => (parseNum(v ?? '') ?? 0) > 0 ? null : 'Введите число',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(_unit),
                      initialValue: _unit,
                      decoration: const InputDecoration(labelText: 'Единица'),
                      items: [for (final u in {...partUnits, _unit}) DropdownMenuItem(value: u, child: Text(u))],
                      onChanged: (v) => setState(() => _unit = v ?? _unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _supplierId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Поставщик'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Не выбран')),
                  for (final s in store.suppliers) DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _supplierId = v),
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _comment, maxLines: 2, decoration: const InputDecoration(labelText: 'Комментарий', alignLabelWithHint: true)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: body(14, color: C.red)),
              ],
              const SizedBox(height: 20),
              SizedBox(height: 52, child: OrangeButton(label: _saving ? 'Сохраняю…' : 'Создать заявку', onPressed: _saving ? () {} : _save)),
            ],
          ),
        ),
      ),
    );
  }
}
