part of '../main.dart';

// ============================================================
// ИМПОРТ ОБОРУДОВАНИЯ из Excel (.xlsx) или CSV.
// Совпадение по инвентарному номеру — обновить, иначе создать. Пустая ячейка не стирает данные.
// ============================================================

class EquipmentImportRow {
  final String inventory;
  final String name;
  final String type;
  final String workshop;
  final String model;
  final String manufacturer;
  final String serial;
  final int? year;
  final String location;
  final String responsible;
  final int? intervalDays;

  const EquipmentImportRow({
    required this.inventory,
    this.name = '',
    this.type = '',
    this.workshop = '',
    this.model = '',
    this.manufacturer = '',
    this.serial = '',
    this.year,
    this.location = '',
    this.responsible = '',
    this.intervalDays,
  });
}

/// Столбцы файла по заголовкам. Порядок важен: «Заводской номер» — не инвентарный, «Тип оборудования» — не название
Map<String, int> _equipmentColumns(List<String> header) {
  const rules = [
    ('inventory', ['инвентарн', 'инв.', 'инв ']),
    ('serial', ['заводск', 'серийн']),
    ('interval', ['периодичн', 'интервал']),
    ('year', ['год']),
    ('type', ['тип', 'шаблон']),
    ('manufacturer', ['изготовит', 'производит']),
    ('responsible', ['ответствен']),
    ('workshop', ['цех', 'участок']),
    ('location', ['место', 'размещен']),
    ('model', ['модель', 'марка']),
    ('name', ['наименован', 'название', 'оборудован', 'станок']),
  ];
  final columns = <String, int>{};
  for (var i = 0; i < header.length; i++) {
    final h = header[i].trim().toLowerCase();
    if (h.isEmpty) continue;
    for (final (key, words) in rules) {
      if (words.any(h.contains) && !columns.containsKey(key)) {
        columns[key] = i;
        break;
      }
    }
  }
  return columns;
}

/// Таблица → строки импорта и список ошибок. Заголовок ищем в первых строках: над ним бывает шапка отчёта
(List<EquipmentImportRow>, List<String>) buildEquipmentImportRows(List<List<String>> table) {
  var headerAt = -1;
  var columns = <String, int>{};
  for (var i = 0; i < table.length && i < 30; i++) {
    final c = _equipmentColumns(table[i]);
    if (c.containsKey('inventory')) {
      headerAt = i;
      columns = c;
      break;
    }
  }
  if (headerAt < 0) return (<EquipmentImportRow>[], ['Не найден столбец «Инвентарный номер»']);

  final errors = <String>[];
  final rows = <EquipmentImportRow>[];
  final seen = <String>{};
  for (var i = headerAt + 1; i < table.length; i++) {
    final row = table[i];
    String cell(String key) {
      final at = columns[key];
      return at == null || at >= row.length ? '' : row[at].trim();
    }

    final inventory = cell('inventory');
    final line = 'Строка ${i + 1}';
    if (inventory.isEmpty) {
      if (row.any((c) => c.trim().isNotEmpty)) errors.add('$line: нет инвентарного номера');
      continue;
    }
    if (!seen.add(inventory.toLowerCase())) {
      errors.add('$line: номер «$inventory» уже встречался в файле');
      continue;
    }

    int? number(String key) => cell(key).isEmpty ? null : parseNum(cell(key))?.toInt();
    final year = number('year');
    if (cell('year').isNotEmpty && (year == null || year < 1900 || year > DateTime.now().year + 1)) {
      errors.add('$line («$inventory»): год «${cell('year')}» — не подходит');
      continue;
    }
    final interval = number('interval');
    if (cell('interval').isNotEmpty && (interval == null || interval <= 0)) {
      errors.add('$line («$inventory»): периодичность «${cell('interval')}» — нужно число дней');
      continue;
    }
    rows.add(EquipmentImportRow(
      inventory: inventory,
      name: cell('name'),
      type: cell('type'),
      workshop: cell('workshop'),
      model: cell('model'),
      manufacturer: cell('manufacturer'),
      serial: cell('serial'),
      year: year,
      location: cell('location'),
      responsible: cell('responsible'),
      intervalDays: interval,
    ));
  }
  return (rows, errors);
}

class EquipmentImportScreen extends StatefulWidget {
  const EquipmentImportScreen({super.key});

  @override
  State<EquipmentImportScreen> createState() => _EquipmentImportScreenState();
}

class _EquipmentImportScreenState extends State<EquipmentImportScreen> {
  String? _fileName;
  List<EquipmentImportRow> _rows = [];
  List<String> _errors = [];
  final Map<String, EquipmentTemplate> _newTemplates = {}; // id сохраняются между повторами загрузки
  bool _saving = false;
  String? _error;

  Equipment? _existing(EquipmentImportRow r) {
    final inv = r.inventory.toLowerCase();
    for (final e in store.equipment) {
      if (e.inventoryNumber.toLowerCase() == inv) return e;
    }
    return null;
  }

  /// Новому станку нужно название; у существующего пустая ячейка ничего не меняет
  bool _valid(EquipmentImportRow r) => r.name.isNotEmpty || _existing(r) != null;

  Future<void> _pickFile() async {
    try {
      final f = await fp.FilePicker.pickFile(
        type: fp.FileType.custom,
        allowedExtensions: const ['xlsx', 'csv', 'txt'],
      );
      if (f == null) return;
      final Uint8List bytes = await f.readAsBytes();
      final table = f.name.toLowerCase().endsWith('.xlsx') ? readXlsx(bytes) : parseCsv(decodeCsvBytes(bytes));
      final (rows, errors) = buildEquipmentImportRows(table);
      if (!mounted) return;
      setState(() {
        _fileName = f.name;
        _rows = rows.where(_valid).toList();
        _errors = [
          ...errors,
          for (final r in rows)
            if (!_valid(r)) 'Номер «${r.inventory}»: новому станку нужно название',
        ];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Не удалось прочитать файл: $e');
    }
  }

  Future<void> _downloadTemplate() => saveCsv(context, 'Шаблон_оборудования', const [
        ['Инвентарный номер', 'Наименование', 'Тип', 'Цех', 'Модель', 'Изготовитель', 'Заводской номер', 'Год выпуска',
            'Место установки', 'Ответственный', 'Периодичность ТО, дней'],
        ['ИН-001', 'Токарный станок', 'Токарный', 'Цех №1', '16К20', 'Красный пролетарий', '48213', 2011, 'Участок 4', 'Петров А.С.', 180],
      ]);

  /// id шаблона по названию: существующий, новый или шаблон по умолчанию
  String _templateId(String type, Equipment? old) {
    if (type.isEmpty) {
      if (old != null) return old.templateId;
      if (store.templates.isNotEmpty) return store.templates.first.id;
      type = 'Оборудование';
    }
    final key = type.toLowerCase();
    for (final t in store.templates) {
      if (t.title.toLowerCase() == key) return t.id;
    }
    return (_newTemplates[key] ??= EquipmentTemplate(id: store.newId(), title: type, defaultName: type)).id;
  }

  Equipment _merged(EquipmentImportRow r) {
    final old = _existing(r);
    String pick(String v, String? was) => v.isNotEmpty ? v : (was ?? '');
    return Equipment(
      id: old?.id ?? store.newId(),
      templateId: _templateId(r.type, old),
      name: pick(r.name, old?.name),
      model: pick(r.model, old?.model),
      inventoryNumber: old?.inventoryNumber ?? r.inventory,
      workshop: pick(r.workshop, old?.workshop),
      manufacturer: pick(r.manufacturer, old?.manufacturer),
      serialNumber: pick(r.serial, old?.serialNumber),
      year: r.year ?? old?.year,
      location: pick(r.location, old?.location),
      responsible: pick(r.responsible, old?.responsible),
      intervalDays: r.intervalDays ?? old?.intervalDays ?? 180,
      state: old?.state ?? EquipmentState.working,
      values: old?.values,
      documents: old?.documents,
    );
  }

  Future<void> _import() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final rootContext = navigator.context;
    try {
      final merged = [for (final r in _rows) (_existing(r) == null, _merged(r))];
      final created = [for (final (isNew, e) in merged) if (isNew) e];
      await store.importEquipment(_newTemplates.values.toList(), [for (final (_, e) in merged) e]);
      if (!mounted) return;
      final printQr = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Импорт завершён', style: cond(22)),
          content: Text(
            'Создано: ${created.length}\nОбновлено: ${merged.length - created.length}\nОшибки: ${_errors.length}',
            style: body(15),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Закрыть')),
            if (created.isNotEmpty)
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Напечатать QR', style: cond(16, color: C.orange))),
          ],
        ),
      );
      navigator.pop();
      if (printQr == true && rootContext.mounted) await printQrLabels(rootContext, created);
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
    final created = _rows.where((r) => _existing(r) == null).length;
    const previewLimit = 30;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: pagePadding(context),
          children: [
            const DetailTopBar(caption: 'Оборудование · импорт', icon: Icons.close),
            const SizedBox(height: 12),
            Text('Импорт оборудования', style: cond(30)),
            const SizedBox(height: 8),
            Text(
              'Файл Excel (.xlsx) или CSV с заголовками столбцов. Обязателен инвентарный номер; для новых станков — ещё '
              'наименование. Станок с таким номером обновится, пустые ячейки его данные не сотрут.',
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ToolButton(label: 'Скачать шаблон', icon: Icons.file_download_outlined, onPressed: _downloadTemplate),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _saving ? null : _pickFile,
              child: DashedBox(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    Icon(Icons.upload_file_outlined, color: C.orange, size: 28),
                    const SizedBox(height: 6),
                    Text(_fileName ?? 'Выбрать файл', style: cond(17)),
                  ],
                ),
              ),
            ),
            if (_fileName != null) ...[
              const SizedBox(height: 14),
              pcKpiRow([
                PcKpiCard(value: '$created', label: 'создать'),
                PcKpiCard(value: '${_rows.length - created}', label: 'обновить'),
                PcKpiCard(value: '${_errors.length}', label: 'ошибки'),
              ]),
            ],
            if (_errors.isNotEmpty) ...[
              const SectionTitle('Эти строки не загрузятся'),
              WhiteBox(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in _errors.take(20)) Text(e, style: body(13, color: C.red)),
                    if (_errors.length > 20) Text('…и ещё ${_errors.length - 20}', style: body(13, color: C.muted)),
                  ],
                ),
              ),
            ],
            if (_rows.isNotEmpty) ...[
              SectionHeader(
                title: 'Предпросмотр',
                note: _rows.length > previewLimit ? 'первые $previewLimit из ${_rows.length}' : '${_rows.length} ед.',
              ),
              WhiteBox(
                child: Column(
                  children: [
                    for (final r in _rows.take(previewLimit))
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                        child: Row(
                          children: [
                            SizedBox(width: 90, child: Text(r.inventory, style: mono(14))),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.name.isEmpty ? (_existing(r)?.title ?? '') : '${r.name} ${r.model}'.trim(), style: body(14)),
                                  Text(
                                    [r.type, r.workshop, if (r.year != null) '${r.year}'].where((s) => s.isNotEmpty).join(' · '),
                                    style: body(12, color: C.muted),
                                  ),
                                ],
                              ),
                            ),
                            Text(_existing(r) == null ? 'новый' : 'обновится', style: body(13, color: C.muted)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: body(14, color: C.red)),
            ],
            if (_rows.isNotEmpty) ...[
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: OrangeButton(
                  label: _saving ? 'Загружаю…' : 'Загрузить: ${_rows.length} ед.',
                  icon: Icons.file_upload_outlined,
                  onPressed: _saving ? () {} : _import,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
