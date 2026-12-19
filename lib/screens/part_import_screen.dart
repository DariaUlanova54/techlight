part of '../main.dart';

// ============================================================
// ИМПОРТ НОМЕНКЛАТУРЫ И ОСТАТКОВ из Excel (.xlsx) или CSV (выгрузка из 1С, таблица завода).
// Сначала предпросмотр, затем загрузка одной транзакцией. Остаток из файла становится
// фактическим: повторный импорт того же файла ничего не удвоит.
// ============================================================

class ImportRow {
  final String name;
  final String article;
  final String unit;
  final String category;
  final String location;
  final double? minQty;
  final double? price;
  double? qty; // null — в файле нет остатка, текущий не меняем

  ImportRow({
    required this.name,
    this.article = '',
    this.unit = '',
    this.category = '',
    this.location = '',
    this.minQty,
    this.price,
    this.qty,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'article': article,
        'unit': unit,
        'category': category,
        'location': location,
        'min_qty': minQty,
        'price': price,
        'qty': qty,
      };
}

/// Windows-1251, символы 0x80–0xBF (0xC0–0xFF — подряд от «А» до «я»)
const _cp1251High = 'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—�™љ›њќћџ ЎўЈ¤Ґ¦§Ё©Є«¬­®Ї°±Ііґµ¶·ё№є»јЅѕї';

/// CSV из Excel — UTF-8, а выгрузки из 1С часто в Windows-1251
String decodeCsvBytes(Uint8List bytes) {
  final hasBom = bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF;
  final data = hasBom ? bytes.sublist(3) : bytes;
  try {
    return utf8.decode(data);
  } on FormatException {
    return String.fromCharCodes([
      for (final b in data)
        if (b < 0x80) b else if (b >= 0xC0) 0x0410 + b - 0xC0 else _cp1251High.codeUnitAt(b - 0x80),
    ]);
  }
}

/// Разбирает CSV с разделителем «;», «,» или табуляцией и кавычками
List<List<String>> parseCsv(String text) {
  final sample = text.split('\n').take(20).join();
  final delimiter = [';', ',', '\t'].reduce((a, b) => b.allMatches(sample).length > a.allMatches(sample).length ? b : a);
  final table = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"' && i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (c == '"') {
        quoted = false;
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == delimiter) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n') {
      row.add(cell.toString());
      cell.clear();
      table.add(row);
      row = [];
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    table.add(row);
  }
  return table;
}

/// Читает первый лист .xlsx (это zip с xml-файлами внутри)
List<List<String>> readXlsx(Uint8List bytes) {
  final zip = arc.ZipDecoder().decodeBytes(bytes);
  String? read(String name) {
    final f = zip.findFile(name);
    return f == null ? null : utf8.decode(f.content);
  }

  Iterable<xml.XmlElement> named(xml.XmlNode node, String name) =>
      node.descendantElements.where((e) => e.localName == name);

  final shared = <String>[];
  final sharedXml = read('xl/sharedStrings.xml');
  if (sharedXml != null) {
    for (final si in named(xml.XmlDocument.parse(sharedXml), 'si')) {
      shared.add(named(si, 't').map((t) => t.innerText).join());
    }
  }

  final sheetName = zip.files
      .map((f) => f.name)
      .where((n) => n.startsWith('xl/worksheets/') && n.endsWith('.xml'))
      .fold<String?>(null, (best, n) => best == null || n.compareTo(best) < 0 ? n : best);
  final sheetXml = sheetName == null ? null : read(sheetName);
  if (sheetXml == null) throw const FormatException('В файле нет листов');

  final table = <List<String>>[];
  for (final rowEl in named(xml.XmlDocument.parse(sheetXml), 'row')) {
    final row = <String>[];
    for (final c in rowEl.childElements.where((e) => e.localName == 'c')) {
      var column = 0;
      for (final ch in (c.getAttribute('r') ?? '').codeUnits) {
        if (ch < 0x41 || ch > 0x5A) break; // только буквы столбца: «B» из «B12»
        column = column * 26 + ch - 0x40;
      }
      final index = column == 0 ? row.length : column - 1;
      while (row.length <= index) {
        row.add('');
      }
      final raw = named(c, 'v').firstOrNull?.innerText ?? '';
      row[index] = switch (c.getAttribute('t')) {
        's' => (int.tryParse(raw) ?? -1) < shared.length && (int.tryParse(raw) ?? -1) >= 0 ? shared[int.parse(raw)] : '',
        'inlineStr' => named(c, 't').map((t) => t.innerText).join(),
        _ => raw,
      };
    }
    table.add(row);
  }
  return table;
}

/// Столбцы файла по заголовкам. Порядок важен: «Минимальный остаток» — это минимум, а не остаток
Map<String, int> _importColumns(List<String> header) {
  const rules = [
    ('min', ['миним', 'мин.']),
    ('price', ['цена']),
    ('qty', ['остаток', 'количеств', 'кол-во', 'кол.']),
    ('article', ['артикул', 'каталожн', 'код']),
    ('unit', ['единиц', 'ед.']),
    ('category', ['категори', 'группа']),
    ('location', ['место', 'стеллаж', 'ячейк', 'полка', 'склад']),
    ('name', ['наименован', 'название', 'номенклатур', 'позиция']),
  ];
  final columns = <String, int>{};
  for (var i = 0; i < header.length; i++) {
    final h = header[i].trim().toLowerCase();
    if (h.isEmpty) continue;
    for (final (key, words) in rules) {
      if ((words.any(h.contains) || (key == 'unit' && h == 'ед')) && !columns.containsKey(key)) {
        columns[key] = i;
        break;
      }
    }
  }
  return columns;
}

/// Таблица → строки импорта и список ошибок. Заголовок ищем в первых строках: у 1С над ним бывает шапка отчёта
(List<ImportRow>, List<String>) buildImportRows(List<List<String>> table) {
  var headerAt = -1;
  var columns = <String, int>{};
  for (var i = 0; i < table.length && i < 30; i++) {
    final c = _importColumns(table[i]);
    if (c.containsKey('name')) {
      headerAt = i;
      columns = c;
      break;
    }
  }
  if (headerAt < 0) return (<ImportRow>[], ['Не найден столбец с названием (Наименование, Название или Номенклатура)']);

  final errors = <String>[];
  final merged = <String, ImportRow>{};
  for (var i = headerAt + 1; i < table.length; i++) {
    final row = table[i];
    String cell(String key) {
      final at = columns[key];
      return at == null || at >= row.length ? '' : row[at].trim();
    }

    final name = cell('name');
    if (name.isEmpty) continue;
    final line = 'Строка ${i + 1} («$name»)';

    double? number(String key, String label) {
      final text = cell(key);
      if (text.isEmpty) return null;
      final n = parseNum(text);
      if (n == null || n < 0) {
        errors.add('$line: $label «$text» — не подходит');
        throw const FormatException();
      }
      return n;
    }

    final ImportRow item;
    try {
      item = ImportRow(
        name: name,
        article: cell('article'),
        unit: cell('unit'),
        category: cell('category'),
        location: cell('location'),
        minQty: number('min', 'минимум'),
        price: number('price', 'цена'),
        qty: number('qty', 'остаток'),
      );
    } on FormatException {
      continue;
    }

    // одна номенклатура на разных складах 1С: остатки складываем
    final key = (item.article.isNotEmpty ? item.article : item.name).toLowerCase();
    final same = merged[key];
    if (same == null) {
      merged[key] = item;
    } else if (item.qty != null) {
      same.qty = (same.qty ?? 0) + item.qty!;
    }
  }
  return (merged.values.toList(), errors);
}

class PartImportScreen extends StatefulWidget {
  const PartImportScreen({super.key});

  @override
  State<PartImportScreen> createState() => _PartImportScreenState();
}

class _PartImportScreenState extends State<PartImportScreen> {
  String? _fileName;
  List<ImportRow> _rows = [];
  List<String> _errors = [];
  bool _saving = false;
  String? _error;

  Part? _existing(ImportRow r) {
    final article = r.article.toLowerCase();
    final name = r.name.toLowerCase();
    for (final p in store.parts) {
      if (article.isNotEmpty && p.article.toLowerCase() == article) return p;
    }
    for (final p in store.parts) {
      if (p.name.toLowerCase() == name && (article.isEmpty || p.article.isEmpty)) return p;
    }
    return null;
  }

  Future<void> _pickFile() async {
    try {
      final f = await fp.FilePicker.pickFile(
        type: fp.FileType.custom,
        allowedExtensions: const ['xlsx', 'csv', 'txt'],
      );
      if (f == null) return;
      final Uint8List bytes = await f.readAsBytes();
      final table = f.name.toLowerCase().endsWith('.xlsx') ? readXlsx(bytes) : parseCsv(decodeCsvBytes(bytes));
      final (rows, errors) = buildImportRows(table);
      if (!mounted) return;
      setState(() {
        _fileName = f.name;
        _rows = rows;
        _errors = errors;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Не удалось прочитать файл: $e');
    }
  }

  Future<void> _import() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final res = await store.importParts([for (final r in _rows) r.toJson()]);
      navigator.pop();
      messenger.showSnackBar(SnackBar(
        content: Text('Импорт: новых ${res['created']}, обновлено ${res['updated']}, движений ${res['movements']}'),
      ));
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
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            const DetailTopBar(caption: 'Склад · импорт', icon: Icons.close),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
              child: Text('Импорт номенклатуры', style: cond(30)),
            ),
            const SizedBox(height: 8),
            Text(
              'Файл Excel (.xlsx) или CSV с заголовками столбцов: название, артикул, единица, остаток, цена, место. '
              'Старый формат .xls пересохраните в .xlsx. Позиции ищутся по артикулу, затем по названию. '
              'Остаток из файла станет фактическим: разница запишется корректировкой «Начальный остаток».',
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: _saving ? null : _pickFile,
              child: DashedBox(
                color: C.line,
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
              WhiteBox(
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StatCell(value: '$created', label: 'новых', color: C.green),
                      const VerticalDivider(width: 1, color: C.lineSoft),
                      StatCell(value: '${_rows.length - created}', label: 'обновится'),
                      const VerticalDivider(width: 1, color: C.lineSoft),
                      StatCell(value: '${_errors.length}', label: 'с ошибками', color: _errors.isEmpty ? C.ink : C.red),
                    ],
                  ),
                ),
              ),
            ],
            if (_errors.isNotEmpty) ...[
              const SectionTitle('Эти строки не загрузятся'),
              WhiteBox(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in _errors.take(20)) Text(e, style: body(13, color: C.red)),
                    if (_errors.length > 20)
                      Text('…и ещё ${_errors.length - 20}', style: body(13, color: C.muted)),
                  ],
                ),
              ),
            ],
            if (_rows.isNotEmpty) ...[
              SectionHeader(
                title: 'Предпросмотр',
                note: _rows.length > previewLimit ? 'первые $previewLimit из ${_rows.length}' : '${_rows.length} поз.',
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.name, style: cond(15)),
                                  Text(
                                    [
                                      _existing(r) == null ? 'новая' : 'обновится',
                                      if (r.article.isNotEmpty) 'арт. ${r.article}',
                                      r.location,
                                      if (r.price != null) fmtMoney(r.price!),
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                    style: body(12, color: C.muted),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              r.qty == null ? '—' : '${fmtQty(r.qty!)} ${r.unit.isEmpty ? 'шт' : r.unit}',
                              style: mono(14),
                            ),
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
                height: 56,
                child: OrangeButton(
                  label: _saving
                      ? 'Загружаю…'
                      : 'Загрузить ${_rows.length} ${plural(_rows.length, 'позицию', 'позиции', 'позиций')}',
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
