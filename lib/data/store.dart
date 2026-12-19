part of '../main.dart';

// ============================================================
// ХРАНИЛИЩЕ: данные из Supabase.
// При запуске всё загружается в память (loadAll), экраны читают
// списки как раньше, а каждое изменение сразу отправляется в базу.
// ============================================================

SupabaseClient get db => Supabase.instance.client;

/// Случайный UUID — id новой записи создаём сами, чтобы сразу открыть паспорт
String uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

WorkType workTypeFrom(String? s) =>
    WorkType.values.firstWhere((v) => v.name == s, orElse: () => WorkType.inspection);

EquipmentState stateFrom(String? s) =>
    EquipmentState.values.firstWhere((v) => v.name == s, orElse: () => EquipmentState.working);

CriterionType criterionTypeFrom(String? s) =>
    CriterionType.values.firstWhere((v) => v.name == s, orElse: () => CriterionType.text);

MovementType movementTypeFrom(String? s) =>
    MovementType.values.firstWhere((v) => v.dbName == s, orElse: () => MovementType.adjust);

double _toDouble(Object? v) => ((v ?? 0) as num).toDouble();

/// Понятный текст ошибки складской операции: сервер сам пишет, чего не хватает
String stockErrorText(Object e) {
  if (e is PostgrestException) return e.message;
  final text = e.toString();
  if (const ['SocketException', 'ClientException', 'TimeoutException', 'Failed host lookup'].any(text.contains)) {
    return 'Нет связи с сервером. Ничего не сохранено — повторите, когда появится сеть';
  }
  return errorText(e);
}

String sqlDate(DateTime d) => d.toIso8601String().substring(0, 10);

String fmtSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 100 * 1024) return '${(bytes / 1024).round()} КБ';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} МБ';
}

/// Запись журнала, которая ещё не попала в базу. Хранится на устройстве до успешной отправки
class _PendingRecord {
  final MaintenanceRecord record;
  final Map<String, String> photoFiles; // путь в Storage → файл на устройстве
  bool ready; // фото уже сохранены на устройстве, можно отправлять
  String? error;

  _PendingRecord(this.record, this.photoFiles, {this.ready = false});

  Map<String, dynamic> toJson() => {
        'id': record.id,
        'created_by': record.createdBy,
        'equipment_id': record.equipmentId,
        'date': record.date.toIso8601String(),
        'type': record.type.name,
        'unit': record.unit,
        'description': record.description,
        'parts': record.parts,
        'master': record.master,
        'downtime_hours': record.downtimeHours,
        'comment': record.comment,
        'parts_cost': record.partsCost,
        'photos': record.photos,
        'photo_files': photoFiles,
      };

  factory _PendingRecord.fromJson(Map<String, dynamic> j) => _PendingRecord(
        MaintenanceRecord(
          id: j['id'],
          createdBy: j['created_by'],
          equipmentId: j['equipment_id'],
          date: DateTime.parse(j['date']),
          type: workTypeFrom(j['type']),
          unit: j['unit'] ?? '',
          description: j['description'] ?? '',
          parts: j['parts'] ?? '',
          master: j['master'] ?? '',
          downtimeHours: _toDouble(j['downtime_hours']),
          comment: j['comment'] ?? '',
          partsCost: _toDouble(j['parts_cost']),
          photos: [for (final p in (j['photos'] as List? ?? [])) p.toString()],
        ),
        (j['photo_files'] as Map? ?? {}).cast<String, String>(),
        ready: true,
      );
}

class AppStore extends ChangeNotifier {
  final List<EquipmentTemplate> templates = [];
  final List<Equipment> equipment = [];
  final List<MaintenanceRecord> records = [];

  /// Склад. warehouseReady = false — в базе ещё не выполнен supabase/warehouse.sql
  bool warehouseReady = false;
  final List<Part> parts = [];
  final List<StockMovement> recentMovements = []; // за последние 400 дней: аналитика и траты по станкам
  final Map<String, Set<String>> _partEquipment = {}; // позиция → подходящие станки
  final Map<String, (double, double)> _stock = {}; // позиция → (остаток, стоимость)
  final Map<String, List<(double, double)>> _lots = {}; // позиция → партии (остаток, цена), старые первыми

  /// Растёт при каждой загрузке склада: экраны с историей движений по нему запрашивают её заново
  int stockRevision = 0;

  /// График ППР, обходы, бюджет, закупки. opsReady = false — не выполнен supabase/operations.sql
  bool opsReady = false;
  final List<WorkOrder> workOrders = [];
  final List<ChecklistTemplate> checklistTemplates = [];
  final List<ChecklistRun> checklistRuns = [];
  final List<Supplier> suppliers = [];
  final List<PurchaseRequest> purchases = [];
  final Map<String, double> _budget = {}; // «год:станок» → план
  bool _pprEnsured = false;

  /// Текст последней ошибки сохранения (если была)
  String? lastError;

  // ---------- Загрузка ----------

  Future<void> loadAll() async {
    if (!_pendingLoaded) await loadPendingRecords();
    final t = await db.from('templates').select('*, criteria(*)').order('created_at');
    final e = await db.from('equipment').select('*, documents(*)').order('inventory_number');
    final r = await db.from('records').select().order('date', ascending: false);

    templates
      ..clear()
      ..addAll(t.map(_templateFromRow));
    equipment
      ..clear()
      ..addAll(e.map(_equipmentFromRow));
    records
      ..clear()
      ..addAll(r.map(_recordFromRow));
    mergePendingRecords();
    await _loadWarehouse();
    await _loadOps();
    await _loadPlantName();
    await _loadModules();
    await loadReadNotices();
    notifyListeners();
    startRealtime();
    if (_pending.isNotEmpty) flushPendingRecords();
  }

  // ---------- Платные модули: таблица plant_modules, включает только владелец системы ----------

  final Set<String> enabledModules = {};

  bool isModuleEnabled(String key) => enabledModules.contains(key);

  Future<void> _loadModules() async {
    try {
      final rows = await db.from('plant_modules').select('key').eq('enabled', true);
      enabledModules
        ..clear()
        ..addAll(rows.map((r) => r['key'] as String));
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST205' || e.code == '42P01') enabledModules.clear(); // не выполнен modules.sql
      debugPrint('Модули не загружены: ${e.message}');
    } catch (e) {
      debugPrint('Модули не загружены: $e');
    }
  }

  // ---------- Название предприятия ----------

  String plantName = 'ТехЛайт';

  Future<void> _loadPlantName() async {
    try {
      final row = await db.from('settings').select('value').eq('key', 'plant_name').maybeSingle();
      final name = (row?['value'] ?? '').toString().trim();
      plantName = name.isEmpty ? 'ТехЛайт' : name;
    } catch (e) {
      debugPrint('Название предприятия не загружено: $e');
    }
  }

  /// Только администратор (проверяет база)
  Future<void> setPlantName(String name) async {
    await db.from('settings').upsert({'key': 'plant_name', 'value': name});
    plantName = name;
    notifyListeners();
  }

  // ---------- Очередь записей журнала: сначала на устройство, потом в базу ----------

  static const _pendingPrefsKey = 'pending_records';
  final List<_PendingRecord> _pending = [];
  bool _pendingLoaded = false;
  bool _flushing = false;
  Timer? _retryTimer;

  int get pendingCount => _pending.length;

  /// Ошибка сервера по записи из очереди (при отсутствии связи — null)
  String? get pendingError => _pending.map((p) => p.error).nonNulls.firstOrNull;

  bool isPending(MaintenanceRecord r) => _pending.any((p) => p.record.id == r.id);

  Future<void> loadPendingRecords() async {
    _pendingLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = jsonDecode(prefs.getString(_pendingPrefsKey) ?? '[]') as List;
      _pending
        ..clear()
        ..addAll(list.map((j) => _PendingRecord.fromJson((j as Map).cast<String, dynamic>())));
    } catch (e) {
      debugPrint('Не удалось прочитать очередь записей: $e');
    }
  }

  Future<void> _savePending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingPrefsKey, jsonEncode([for (final p in _pending) if (p.ready) p.toJson()]));
  }

  /// После загрузки из базы неотправленные записи остаются в списке, а статус станка учитывает их
  void mergePendingRecords() {
    final loaded = records.map((r) => r.id).toSet();
    for (final p in _pending) {
      if (!loaded.contains(p.record.id)) records.add(p.record);
      final e = tryById(p.record.equipmentId);
      if (e == null) continue;
      if (p.record.type == WorkType.breakdown) e.state = EquipmentState.repair;
      if (p.record.type == WorkType.repair) e.state = EquipmentState.working;
    }
  }

  /// Через общую очередь: новый станок должен попасть в базу раньше своей записи
  void flushPendingRecords() => _save(_sendPending);

  Future<void> _sendPending() async {
    if (_flushing) return;
    _flushing = true;
    try {
      for (final p in [..._pending]) {
        if (!p.ready) continue;
        try {
          await _sendRecord(p);
        } on PostgrestException catch (err) {
          // сервер отказал: запись остаётся в очереди, остальные отправляем
          p.error = err.message;
          notifyListeners();
          continue;
        } on StorageException catch (err) {
          p.error = err.message;
          notifyListeners();
          continue;
        } catch (err) {
          debugPrint('Нет связи, запись отправится позже: $err');
          break;
        }
        _pending.remove(p);
        await _savePending();
        for (final file in p.photoFiles.values) {
          try {
            await io.File(file).delete();
          } catch (_) {}
        }
        notifyListeners();
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _sendRecord(_PendingRecord p) async {
    final r = p.record;
    for (final x in p.photoFiles.entries) {
      final file = io.File(x.value);
      if (await file.exists()) await uploadFile(x.key, await file.readAsBytes());
    }
    final row = {
      'id': r.id,
      'equipment_id': r.equipmentId,
      'date': sqlDate(r.date),
      'type': r.type.name,
      'unit': r.unit,
      'description': r.description,
      'parts': r.parts,
      'master': r.master,
      'downtime_hours': r.downtimeHours,
    };
    try {
      // повтор после потерянного ответа ничего не задвоит и не перезапишет исправления
      await db.from('records').upsert({
        ...row,
        'comment': r.comment,
        'parts_cost': r.partsCost,
        if (r.photos.isNotEmpty) 'photos': r.photos,
      }, onConflict: 'id', ignoreDuplicates: true);
    } on PostgrestException catch (err) {
      // В базе ещё нет новых колонок (не выполнен supabase_migration.sql) — сохраняем без них
      if (err.code != 'PGRST204') rethrow;
      await db.from('records').upsert(row, onConflict: 'id', ignoreDuplicates: true);
      lastError = 'Комментарий и стоимость запчастей не сохранены: выполните supabase_migration.sql';
    }
    final state = switch (r.type) {
      WorkType.breakdown => EquipmentState.repair,
      WorkType.repair => EquipmentState.working,
      _ => null,
    };
    if (state != null) await db.from('equipment').update({'state': state.name}).eq('id', r.equipmentId);
  }

  /// Загружает все строки постранично: сервер отдаёт не больше 1000 строк за запрос
  Future<List<Map<String, dynamic>>> _fetchAll(
    Future<List<Map<String, dynamic>>> Function(int from, int to) page,
  ) async {
    const size = 1000;
    final all = <Map<String, dynamic>>[];
    while (true) {
      final rows = await page(all.length, all.length + size - 1);
      all.addAll(rows);
      if (rows.length < size) return all;
    }
  }

  Future<void> _loadOps() async {
    // администратор один раз за сеанс обновляет график: подхватываются новые интервалы ТО
    if (auth.isAdmin && !_pprEnsured) {
      try {
        await db.rpc('ensure_ppr');
        _pprEnsured = true;
      } catch (e) {
        debugPrint('График ППР не обновлён: $e');
      }
    }
    try {
      final loaded = await Future.wait([
        _fetchAll((a, b) => db.from('work_orders').select().order('planned_date').order('id').range(a, b)),
        _fetchAll((a, b) => db.from('checklist_templates').select().order('created_at').order('id').range(a, b)),
        _fetchAll((a, b) => db.from('checklist_runs').select().order('created_at', ascending: false).order('id').range(a, b)),
        _fetchAll((a, b) => db.from('suppliers').select().order('name').order('id').range(a, b)),
        _fetchAll((a, b) => db.from('purchase_requests').select().order('created_at', ascending: false).order('id').range(a, b)),
        _fetchAll((a, b) => db.from('budget_plans').select().order('year').order('equipment_id').range(a, b)),
      ]);
      workOrders
        ..clear()
        ..addAll(loaded[0].map((r) => WorkOrder(
              id: r['id'],
              equipmentId: r['equipment_id'],
              plannedDate: DateTime.parse(r['planned_date']),
              done: r['status'] == 'done',
              recordId: r['record_id'],
            )));
      checklistTemplates
        ..clear()
        ..addAll(loaded[1].map((r) => ChecklistTemplate(
              id: r['id'],
              title: r['title'],
              items: [for (final i in (r['items'] as List? ?? [])) i.toString()],
            )));
      checklistRuns
        ..clear()
        ..addAll(loaded[2].map((r) => ChecklistRun(
              id: r['id'],
              equipmentId: r['equipment_id'],
              title: r['title'],
              answers: [
                for (final a in (r['answers'] as List? ?? []))
                  ChecklistAnswer(a['name'].toString(), a['ok'] == true, (a['note'] ?? '').toString()),
              ],
              author: r['author'] ?? '',
              createdAt: DateTime.parse(r['created_at']).toLocal(),
            )));
      suppliers
        ..clear()
        ..addAll(loaded[3].map((r) => Supplier(
              id: r['id'],
              name: r['name'],
              contact: r['contact'] ?? '',
              phone: r['phone'] ?? '',
              email: r['email'] ?? '',
              note: r['note'] ?? '',
            )));
      purchases
        ..clear()
        ..addAll(loaded[4].map((r) => PurchaseRequest(
              id: r['id'],
              number: (r['number'] as num).toInt(),
              partId: r['part_id'],
              itemName: r['item_name'],
              qty: _toDouble(r['qty']),
              unit: r['unit'] ?? 'шт',
              supplierId: r['supplier_id'],
              status: PurchaseStatus.values.firstWhere((s) => s.dbName == r['status'], orElse: () => PurchaseStatus.created),
              comment: r['comment'] ?? '',
              author: r['author'] ?? '',
              createdAt: DateTime.parse(r['created_at']).toLocal(),
            )));
      _budget
        ..clear()
        ..addEntries(loaded[5].map((r) => MapEntry('${r['year']}:${r['equipment_id']}', _toDouble(r['amount']))));
      opsReady = true;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST205' && e.code != '42P01') rethrow;
      opsReady = false;
    }
  }

  Future<void> _loadWarehouse() async {
    final since = DateTime.now().subtract(const Duration(days: 400)).toUtc().toIso8601String();
    try {
      final loaded = await Future.wait([
        _fetchAll((a, b) => db.from('parts').select().order('name').order('id').range(a, b)),
        _fetchAll((a, b) => db.from('part_equipment').select().order('part_id').order('equipment_id').range(a, b)),
        _fetchAll((a, b) => db.from('part_stock').select().order('part_id').range(a, b)),
        _fetchAll((a, b) => db.from('stock_lots').select('part_id, price, qty_left').gt('qty_left', 0).order('id').range(a, b)),
        _fetchAll((a, b) => db
            .from('stock_movements')
            .select()
            .gte('created_at', since)
            .order('created_at', ascending: false)
            .order('id')
            .range(a, b)),
      ]);
      parts
        ..clear()
        ..addAll(loaded[0].map(_partFromRow));
      _partEquipment.clear();
      for (final row in loaded[1]) {
        (_partEquipment[row['part_id'] as String] ??= {}).add(row['equipment_id'] as String);
      }
      _stock
        ..clear()
        ..addEntries(loaded[2].map((row) =>
            MapEntry(row['part_id'] as String, (_toDouble(row['qty']), _toDouble(row['value'])))));
      _lots.clear();
      for (final row in loaded[3]) {
        (_lots[row['part_id'] as String] ??= []).add((_toDouble(row['qty_left']), _toDouble(row['price'])));
      }
      recentMovements
        ..clear()
        ..addAll(loaded[4].map(_movementFromRow));
      warehouseReady = true;
      stockRevision++;
    } on PostgrestException catch (e) {
      // Таблиц склада ещё нет: остальное приложение работает, вкладка «Склад» подскажет, что выполнить
      if (e.code != 'PGRST205' && e.code != '42P01') rethrow;
      warehouseReady = false;
    }
  }

  // ---------- Живое обновление ----------
  // Supabase Realtime присылает событие, когда кто-то (мастер с телефона,
  // гость с сайта, администратор с ПК) меняет данные — и мы тихо перезагружаем списки.

  RealtimeChannel? _channel;
  Timer? _reloadTimer;

  void startRealtime() {
    _retryTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_pending.isNotEmpty) flushPendingRecords();
    });
    if (_channel != null) return;
    var ch = db.channel('techlight-changes');
    for (final table in [
      'records', 'equipment', 'templates', 'criteria', 'documents',
      if (warehouseReady) ...['parts', 'part_equipment', 'stock_movements'],
      if (opsReady) ...['work_orders', 'checklist_templates', 'checklist_runs', 'budget_plans', 'suppliers', 'purchase_requests'],
    ]) {
      ch = ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (p) {
          if (table == 'records') _notifyIfBreakdown(p);
          _scheduleReload();
        },
      );
    }
    _channel = ch..subscribe();
    initBreakdownNotifications();
  }

  /// Новая поломка от другого человека — уведомление на телефоне
  void _notifyIfBreakdown(PostgresChangePayload p) {
    if (p.eventType != PostgresChangeEvent.insert) return;
    final row = p.newRecord;
    if (row['type'] != 'breakdown' || row['created_by']?.toString() == db.auth.currentUser?.id) return;
    final e = tryById(row['equipment_id'].toString());
    showBreakdownNotification(e?.title ?? 'Оборудование', (row['description'] ?? '').toString());
  }

  /// Несколько изменений подряд → одна перезагрузка через полсекунды
  void _scheduleReload() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        await loadAll();
      } catch (e) {
        debugPrint('Не удалось обновить данные: $e');
      }
    });
  }

  /// Приложение снова открыли после сворачивания: Android мог оборвать соединение,
  /// поэтому переподключаем Realtime и догружаем всё, что изменилось за это время.
  Future<void> refreshAfterResume() async {
    if (!auth.isLoggedIn) return;
    flushPendingRecords();
    try {
      await stopRealtime();
      await loadAll(); // внутри снова запускается Realtime
    } catch (e) {
      debugPrint('Не удалось обновить данные после возврата: $e');
    }
  }

  Future<void> stopRealtime() async {
    _reloadTimer?.cancel();
    _retryTimer?.cancel();
    _retryTimer = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) await db.removeChannel(ch);
  }

  EquipmentTemplate _templateFromRow(Map<String, dynamic> row) {
    final crit = (row['criteria'] as List? ?? []).cast<Map<String, dynamic>>()
      ..sort((a, b) => ((a['position'] ?? 0) as int).compareTo((b['position'] ?? 0) as int));
    return EquipmentTemplate(
      id: row['id'],
      title: row['title'],
      defaultName: row['default_name'] ?? '',
      intervalDays: row['interval_days'] ?? 180,
      criteria: [
        for (final c in crit)
          Criterion(
            c['name'],
            id: c['id'],
            type: criterionTypeFrom(c['type']),
            unit: c['unit'] ?? '',
            required: c['required'] ?? false,
          ),
      ],
    );
  }

  Equipment _equipmentFromRow(Map<String, dynamic> row) {
    final docs = (row['documents'] as List? ?? []).cast<Map<String, dynamic>>();
    final vals = (row['values'] as Map? ?? {});
    return Equipment(
      id: row['id'],
      templateId: row['template_id'] ?? '',
      name: row['name'],
      model: row['model'] ?? '',
      inventoryNumber: row['inventory_number'],
      workshop: row['workshop'] ?? '',
      manufacturer: row['manufacturer'] ?? '',
      serialNumber: row['serial_number'] ?? '',
      year: row['year'],
      location: row['location'] ?? '',
      responsible: row['responsible'] ?? '',
      intervalDays: row['interval_days'] ?? 180,
      state: stateFrom(row['state']),
      values: vals.map((k, v) => MapEntry(k.toString(), v.toString())),
      documents: [
        for (final d in docs)
          DocumentFile(
            d['name'],
            d['ext'] ?? '',
            [
              fmtSize(d['size_bytes'] ?? 0),
              if (d['created_at'] != null) 'загружено ${fmtDate(DateTime.parse(d['created_at']).toLocal())}',
            ].where((s) => s.isNotEmpty).join(' · '),
            id: d['id']?.toString(),
            path: d['path'] ?? '',
          ),
      ],
    );
  }

  MaintenanceRecord _recordFromRow(Map<String, dynamic> row) => MaintenanceRecord(
        id: row['id']?.toString(),
        createdBy: row['created_by']?.toString(),
        editedAt: row['edited_at'] == null ? null : DateTime.parse(row['edited_at']).toLocal(),
        editedBy: row['edited_by'] ?? '',
        equipmentId: row['equipment_id'],
        date: DateTime.parse(row['date']),
        type: workTypeFrom(row['type']),
        unit: row['unit'] ?? '',
        description: row['description'] ?? '',
        parts: row['parts'] ?? '',
        master: row['master'] ?? '',
        downtimeHours: ((row['downtime_hours'] ?? 0) as num).toDouble(),
        comment: row['comment'] ?? '',
        partsCost: ((row['parts_cost'] ?? 0) as num).toDouble(),
        photos: [for (final p in (row['photos'] as List? ?? [])) p.toString()],
      );

  Part _partFromRow(Map<String, dynamic> row) => Part(
        id: row['id'],
        name: row['name'],
        article: row['article'] ?? '',
        unit: row['unit'] ?? 'шт',
        category: row['category'] ?? '',
        location: row['location'] ?? '',
        minQty: _toDouble(row['min_qty']),
        lastPrice: _toDouble(row['last_price']),
        photoPath: row['photo_path'] ?? '',
      );

  StockMovement _movementFromRow(Map<String, dynamic> row) => StockMovement(
        id: row['id'],
        partId: row['part_id'],
        type: movementTypeFrom(row['type']),
        qty: _toDouble(row['qty']),
        price: _toDouble(row['price']),
        amount: _toDouble(row['amount']),
        equipmentId: row['equipment_id'],
        recordId: row['record_id'],
        docNo: row['doc_no'] ?? '',
        supplier: row['supplier'] ?? '',
        reason: row['reason'] ?? '',
        photos: [for (final p in (row['photos'] as List? ?? [])) p.toString()],
        author: row['author'] ?? '',
        createdAt: DateTime.parse(row['created_at']).toLocal(),
      );

  Map<String, dynamic> _equipmentRow(Equipment e) => {
        'template_id': e.templateId.isEmpty ? null : e.templateId,
        'name': e.name,
        'model': e.model,
        'inventory_number': e.inventoryNumber,
        'workshop': e.workshop,
        'manufacturer': e.manufacturer,
        'serial_number': e.serialNumber,
        'year': e.year,
        'location': e.location,
        'responsible': e.responsible,
        'interval_days': e.intervalDays,
        'state': e.state.name,
        'values': e.values,
      };

  // ---------- Сохранение в базу (по очереди, чтобы не перепутать порядок) ----------

  Future<void> _queue = Future.value();

  void _save(Future<void> Function() job) {
    _queue = _queue.then((_) async {
      try {
        await job();
      } catch (e) {
        lastError = '$e';
        debugPrint('Ошибка сохранения в Supabase: $e');
        notifyListeners();
      }
    });
  }

  // ---------- Чтение (как раньше) ----------

  String newId() => uuidV4();

  Equipment byId(String id) => equipment.firstWhere((e) => e.id == id);

  /// Как byId, но без ошибки, если оборудование уже удалено
  Equipment? tryById(String id) {
    for (final e in equipment) {
      if (e.id == id) return e;
    }
    return null;
  }

  EquipmentTemplate templateById(String id) =>
      templates.firstWhere((t) => t.id == id, orElse: () => templates.first);

  /// Поиск по инвентарному номеру или ID из QR-кода
  Equipment? findByCode(String code) {
    final c = extractEquipmentCode(code).toLowerCase();
    for (final e in equipment) {
      if (e.inventoryNumber.toLowerCase() == c || e.id == c) return e;
    }
    return null;
  }

  List<MaintenanceRecord> recordsFor(String equipmentId) =>
      records.where((r) => r.equipmentId == equipmentId).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  DateTime? lastService(Equipment e) {
    for (final r in recordsFor(e.id)) {
      if (r.type == WorkType.maintenance) return r.date;
    }
    return null;
  }

  DateTime? nextService(Equipment e) => lastService(e)?.add(Duration(days: e.intervalDays));

  /// Дней до планового ТО (отрицательное — просрочено, null — ТО ещё не было)
  int? daysToService(Equipment e) {
    final next = nextService(e);
    if (next == null) return null;
    return dateOnly(next).difference(dateOnly(DateTime.now())).inDays;
  }

  DisplayStatus status(Equipment e) {
    if (e.state == EquipmentState.repair) return DisplayStatus.repair;
    if (e.state == EquipmentState.stopped) return DisplayStatus.stopped;
    final days = daysToService(e);
    if (days == null || days < 0) return DisplayStatus.needService;
    return DisplayStatus.ok;
  }

  // ---------- Изменения ----------

  /// Импорт из файла. Ждём ответа сервера, чтобы показать настоящий итог.
  /// Шаблоны и станки с заранее заданными id: повтор после ошибки ничего не задвоит
  Future<void> importEquipment(List<EquipmentTemplate> newTemplates, List<Equipment> rows) async {
    if (newTemplates.isNotEmpty) {
      await db.from('templates').upsert([
        for (final t in newTemplates)
          {'id': t.id, 'title': t.title, 'default_name': t.defaultName, 'interval_days': t.intervalDays},
      ], onConflict: 'id');
    }
    await db.from('equipment').upsert([for (final e in rows) {'id': e.id, ..._equipmentRow(e)}], onConflict: 'id');
    await loadAll();
  }

  void addEquipment(Equipment e) {
    equipment.add(e);
    notifyListeners();
    _save(() async {
      await db.from('equipment').insert({'id': e.id, ..._equipmentRow(e)});
    });
  }

  /// Сохраняет изменённый паспорт (id остаётся прежним)
  void updateEquipment(Equipment e) {
    final i = equipment.indexWhere((x) => x.id == e.id);
    if (i < 0) return;
    equipment[i] = e;
    notifyListeners();
    _save(() async {
      await db.from('equipment').update(_equipmentRow(e)).eq('id', e.id);
    });
  }

  /// Ручная смена статуса станка (работает / в ремонте / законсервирован)
  void setEquipmentState(Equipment e, EquipmentState state) {
    if (e.state == state) return;
    e.state = state;
    notifyListeners();
    _save(() async {
      await db.from('equipment').update({'state': state.name}).eq('id', e.id);
    });
  }

  /// Удаляет оборудование вместе с его записями журнала и документами
  void deleteEquipment(Equipment e) {
    equipment.removeWhere((x) => x.id == e.id);
    records.removeWhere((r) => r.equipmentId == e.id);
    notifyListeners();
    _save(() async {
      await db.from('records').delete().eq('equipment_id', e.id);
      await db.from('documents').delete().eq('equipment_id', e.id);
      await db.from('equipment').delete().eq('id', e.id);
    });
  }

  /// [photoFiles] — байты фото в том же порядке, что пути в r.photos: сначала загружаем их, потом запись
  Future<void> addRecord(MaintenanceRecord r, {List<Uint8List> photoFiles = const []}) async {
    r.id ??= uuidV4(); // id задаём сами, чтобы повтор отправки не создал дубль
    records.add(r);
    final e = byId(r.equipmentId);
    if (r.type == WorkType.breakdown) e.state = EquipmentState.repair;
    if (r.type == WorkType.repair) e.state = EquipmentState.working;
    final item = _PendingRecord(r, {});
    _pending.add(item);
    notifyListeners();
    try {
      if (photoFiles.isNotEmpty) {
        final base = await getApplicationSupportDirectory();
        final dir = await io.Directory('${base.path}/pending_photos').create(recursive: true);
        for (var i = 0; i < photoFiles.length && i < r.photos.length; i++) {
          final file = io.File('${dir.path}/${r.id}-$i');
          await file.writeAsBytes(photoFiles[i], flush: true);
          item.photoFiles[r.photos[i]] = file.path;
        }
      }
      item.ready = true;
      await _savePending();
    } catch (err) {
      item.ready = true; // в памяти запись есть: отправим, пока приложение запущено
      lastError = 'Запись не сохранена на устройстве: $err';
      notifyListeners();
    }
    flushPendingRecords();
  }

  /// Можно ли текущему пользователю исправить запись: админ — любую, мастер — только свою
  bool canEditRecord(MaintenanceRecord r) {
    if (r.id == null || isPending(r)) return false; // ещё не отправлена в базу
    if (auth.isAdmin) return true;
    final me = db.auth.currentUser?.id;
    return me != null && r.createdBy == me;
  }

  /// Исправление записи журнала. Старая версия сохраняется в истории (триггер в базе).
  /// [photoFiles] — байты новых фото; их пути — последние в updated.photos.
  void updateRecord(MaintenanceRecord old, MaintenanceRecord updated, {List<Uint8List> photoFiles = const []}) {
    final id = old.id;
    if (id == null) return;
    final i = records.indexWhere((x) => x.id == id);
    if (i < 0) return;
    updated
      ..id = id
      ..editedAt = DateTime.now()
      ..editedBy = currentMaster;
    records[i] = updated;

    // если исправили вид работ в самой свежей записи станка — пересчитываем статус, как при добавлении
    final e = tryById(updated.equipmentId);
    final latest = recordsFor(updated.equipmentId).firstOrNull;
    final typeChanged = old.type != updated.type;
    if (e != null && typeChanged && latest?.id == id && e.state != EquipmentState.stopped) {
      if (updated.type == WorkType.breakdown) e.state = EquipmentState.repair;
      if (updated.type == WorkType.repair) e.state = EquipmentState.working;
      if (old.type == WorkType.breakdown && updated.type != WorkType.breakdown) e.state = EquipmentState.working;
    }
    notifyListeners();

    _save(() async {
      final newPaths = updated.photos.skip(updated.photos.length - photoFiles.length).toList();
      for (var k = 0; k < photoFiles.length; k++) {
        await uploadFile(newPaths[k], photoFiles[k]);
      }
      await db.from('records').update({
        'date': sqlDate(updated.date),
        'type': updated.type.name,
        'unit': updated.unit,
        'description': updated.description,
        'parts': updated.parts,
        'downtime_hours': updated.downtimeHours,
        'comment': updated.comment,
        'parts_cost': updated.partsCost,
        'photos': updated.photos,
      }).eq('id', id);
      if (e != null && typeChanged) {
        await db.from('equipment').update({'state': e.state.name}).eq('id', e.id);
      }
    });
  }

  /// История исправлений записи (новые сверху): прежние версии строки
  Future<List<Map<String, dynamic>>> recordEdits(String recordId) async {
    final rows = await db
        .from('record_edits')
        .select()
        .eq('record_id', recordId)
        .order('edited_at', ascending: false);
    return rows.cast<Map<String, dynamic>>();
  }

  // ---------- Склад: чтение ----------

  Part? tryPartById(String id) {
    for (final p in parts) {
      if (p.id == id) return p;
    }
    return null;
  }

  double qtyOf(Part p) => _stock[p.id]?.$1 ?? 0;

  /// Стоимость остатка позиции по ценам её партий
  double valueOf(Part p) => _stock[p.id]?.$2 ?? 0;

  /// Заканчивается: остаток не выше минимума. Минимум 0 — позиция не отслеживается
  bool isLow(Part p) => p.minQty > 0 && qtyOf(p) <= p.minQty;

  List<Part> get lowParts => parts.where(isLow).toList();

  Set<String> equipmentIdsFor(Part p) => _partEquipment[p.id] ?? const {};

  List<Part> partsForEquipment(String equipmentId) =>
      parts.where((p) => equipmentIdsFor(p).contains(equipmentId)).toList();

  /// Поиск по QR-коду, id или артикулу
  Part? findPartByCode(String code) {
    final id = extractPartId(code);
    if (id != null) return tryPartById(id);
    final c = code.trim().toLowerCase();
    if (c.isEmpty) return null;
    for (final p in parts) {
      if (p.id == c || p.article.toLowerCase() == c) return p;
    }
    return null;
  }

  /// Сколько будет стоить выдача по партиям (самые старые первыми). Точную сумму считает сервер
  double fifoCost(Part p, double qty) {
    var need = qty;
    var cost = 0.0;
    for (final (left, price) in _lots[p.id] ?? const <(double, double)>[]) {
      if (need <= 0) break;
      final take = min(need, left);
      cost += take * price;
      need -= take;
    }
    return cost;
  }

  Future<List<StockMovement>> movementsForPart(String partId) async {
    final rows = await db
        .from('stock_movements')
        .select()
        .eq('part_id', partId)
        .order('created_at', ascending: false)
        .limit(500);
    return rows.map(_movementFromRow).toList();
  }

  Future<List<StockMovement>> movementsForRecord(String recordId) async {
    final rows = await db.from('stock_movements').select().eq('record_id', recordId).order('created_at');
    return rows.map(_movementFromRow).toList();
  }

  // ---------- Склад: изменения ----------
  // Движения не идут через очередь _save: она глотает ошибки, а здесь пользователь должен
  // сразу увидеть отказ сервера («осталось 1, нужно 2»), пока форма ещё открыта.

  Future<void> refreshWarehouse() async {
    await _loadWarehouse();
    notifyListeners();
  }

  Future<List<String>> _uploadStockPhotos(List<(Uint8List, String)> photos) async {
    final folder = 'stock/${uuidV4()}';
    final paths = <String>[];
    for (var i = 0; i < photos.length; i++) {
      final path = '$folder/${i + 1}.${photos[i].$2}';
      await uploadFile(path, photos[i].$1);
      paths.add(path);
    }
    return paths;
  }

  /// qty — положительное число; только для корректировки со знаком. Возвращает сохранённое движение
  Future<StockMovement> applyMovement(
    Part part,
    MovementType type,
    double qty, {
    double? price,
    String? equipmentId,
    String? recordId,
    String docNo = '',
    String supplier = '',
    String reason = '',
    List<(Uint8List, String)> photos = const [],
  }) async {
    final paths = await _uploadStockPhotos(photos);
    final saved = await db.rpc('apply_movement', params: {
      'p_part_id': part.id,
      'p_type': type.dbName,
      'p_qty': qty,
      'p_price': price,
      'p_equipment_id': equipmentId,
      'p_record_id': recordId,
      'p_doc_no': docNo,
      'p_supplier': supplier,
      'p_reason': reason,
      'p_photos': paths,
    }) as Map;
    await refreshWarehouse();
    return _movementFromRow(saved.cast<String, dynamic>());
  }

  List<Map<String, dynamic>> _itemsJson(List<(Part, double)> items) =>
      [for (final (p, q) in items) {'part_id': p.id, 'qty': q}];

  /// Запись журнала вместе со списаниями: сервер сохранит всё или ничего.
  /// manualCost = null — стоимость посчитает сервер по партиям.
  Future<void> addRecordWithParts(
    MaintenanceRecord r,
    List<(Part, double)> items, {
    double? manualCost,
    List<Uint8List> photoFiles = const [],
  }) async {
    for (var i = 0; i < photoFiles.length && i < r.photos.length; i++) {
      await uploadFile(r.photos[i], photoFiles[i]);
    }
    final res = await db.rpc('add_record_with_parts', params: {
      'p_record': {
        'id': r.id,
        'equipment_id': r.equipmentId,
        'date': sqlDate(r.date),
        'type': r.type.name,
        'unit': r.unit,
        'description': r.description,
        'parts': r.parts,
        'master': r.master,
        'downtime_hours': r.downtimeHours,
        'comment': r.comment,
        'parts_cost': manualCost,
        'photos': r.photos,
      },
      'p_items': _itemsJson(items),
    }) as Map;
    records.add(MaintenanceRecord(
      id: res['id']?.toString(),
      createdBy: r.createdBy,
      equipmentId: r.equipmentId,
      date: r.date,
      type: r.type,
      unit: r.unit,
      description: r.description,
      parts: r.parts,
      master: r.master,
      downtimeHours: r.downtimeHours,
      comment: r.comment,
      partsCost: _toDouble(res['parts_cost']),
      photos: r.photos,
    ));
    final e = tryById(r.equipmentId);
    if (e != null) {
      if (r.type == WorkType.breakdown) e.state = EquipmentState.repair;
      if (r.type == WorkType.repair) e.state = EquipmentState.working;
      _save(() async {
        await db.from('equipment').update({'state': e.state.name}).eq('id', e.id);
      });
    }
    await refreshWarehouse();
  }

  /// Дополнительная выдача по уже сохранённой записи. Возвращает сумму по партиям
  Future<double> issuePartsForRecord(String recordId, String equipmentId, List<(Part, double)> items) async {
    final total = await db.rpc('issue_parts', params: {
      'p_record_id': recordId,
      'p_equipment_id': equipmentId,
      'p_items': _itemsJson(items),
    });
    await refreshWarehouse();
    return _toDouble(total);
  }

  /// Создаёт или изменяет позицию (только администратор). [photo] — новое фото: байты и путь
  void savePart(Part p, Set<String> equipmentIds, {(Uint8List, String)? photo}) {
    final i = parts.indexWhere((x) => x.id == p.id);
    final isNew = i < 0;
    if (isNew) {
      parts.add(p);
    } else {
      parts[i] = p;
    }
    _partEquipment[p.id] = equipmentIds;
    notifyListeners();
    _save(() async {
      if (photo != null) await uploadFile(photo.$2, photo.$1);
      final row = {
        'name': p.name,
        'article': p.article,
        'unit': p.unit,
        'category': p.category,
        'location': p.location,
        'min_qty': p.minQty,
        'photo_path': p.photoPath,
      };
      if (isNew) {
        await db.from('parts').insert({'id': p.id, ...row});
      } else {
        await db.from('parts').update(row).eq('id', p.id);
      }
      await db.from('part_equipment').delete().eq('part_id', p.id);
      if (equipmentIds.isNotEmpty) {
        await db.from('part_equipment').insert([
          for (final id in equipmentIds) {'part_id': p.id, 'equipment_id': id},
        ]);
      }
    });
  }

  /// Импорт номенклатуры и остатков одной транзакцией. Возвращает, сколько создано, изменено и движений
  Future<Map<String, dynamic>> importParts(List<Map<String, dynamic>> rows) async {
    final res = await db.rpc('import_parts', params: {'p_rows': rows}) as Map;
    await refreshWarehouse();
    return res.cast<String, dynamic>();
  }

  // ---------- График ППР, обходы, бюджет, закупки ----------

  Future<void> refreshOps() async {
    await _loadOps();
    notifyListeners();
  }

  /// Пересобрать график сейчас (только администратор)
  Future<void> rebuildPpr() async {
    await db.rpc('ensure_ppr');
    await refreshOps();
  }

  /// Обход требует связи: без неё форма останется открытой с ошибкой, ответы не потеряются
  Future<void> saveChecklistRun(String id, Equipment e, String title, List<ChecklistAnswer> answers) async {
    await db.from('checklist_runs').upsert({
      'id': id,
      'equipment_id': e.id,
      'title': title,
      'answers': [for (final a in answers) a.toJson()],
      'author': currentMaster,
    }, onConflict: 'id', ignoreDuplicates: true);
    await refreshOps();
  }

  void saveChecklistTemplate(ChecklistTemplate t) {
    final i = checklistTemplates.indexWhere((x) => x.id == t.id);
    if (i < 0) {
      checklistTemplates.add(t);
    } else {
      checklistTemplates[i] = t;
    }
    notifyListeners();
    _save(() async {
      await db.from('checklist_templates').upsert({'id': t.id, 'title': t.title, 'items': t.items});
    });
  }

  void deleteChecklistTemplate(ChecklistTemplate t) {
    checklistTemplates.removeWhere((x) => x.id == t.id);
    notifyListeners();
    _save(() async {
      await db.from('checklist_templates').delete().eq('id', t.id);
    });
  }

  double budgetPlan(int year, String equipmentId) => _budget['$year:$equipmentId'] ?? 0;

  /// Факт за год: стоимость запчастей в записях журнала по станку
  double budgetFact(int year, String equipmentId) => records
      .where((r) => r.equipmentId == equipmentId && r.date.year == year)
      .fold(0, (s, r) => s + r.partsCost);

  void setBudgetPlan(int year, String equipmentId, double amount) {
    _budget['$year:$equipmentId'] = amount;
    notifyListeners();
    _save(() async {
      await db.from('budget_plans').upsert({'year': year, 'equipment_id': equipmentId, 'amount': amount});
    });
  }

  Supplier? tryPurchaseSupplier(String? id) {
    for (final s in suppliers) {
      if (s.id == id) return s;
    }
    return null;
  }

  void saveSupplier(Supplier s) {
    final i = suppliers.indexWhere((x) => x.id == s.id);
    if (i < 0) {
      suppliers.add(s);
    } else {
      suppliers[i] = s;
    }
    notifyListeners();
    _save(() async {
      await db.from('suppliers').upsert({
        'id': s.id,
        'name': s.name,
        'contact': s.contact,
        'phone': s.phone,
        'email': s.email,
        'note': s.note,
      });
    });
  }

  Future<void> addPurchase({
    required String itemName,
    required double qty,
    required String unit,
    String? partId,
    String? supplierId,
    String comment = '',
  }) async {
    await db.from('purchase_requests').insert({
      'item_name': itemName,
      'qty': qty,
      'unit': unit,
      'part_id': partId,
      'supplier_id': supplierId,
      'comment': comment,
      'author': currentMaster,
    });
    await refreshOps();
  }

  /// Заявки на всё, что заканчивается, кроме позиций с открытой заявкой. Возвращает число созданных
  Future<int> createPurchasesForLow() async {
    final open = purchases.where((p) => p.status.open).map((p) => p.partId).toSet();
    final todo = lowParts.where((p) => !open.contains(p.id)).toList();
    if (todo.isEmpty) return 0;
    await db.from('purchase_requests').insert([
      for (final p in todo)
        {
          'item_name': p.name,
          // до двух минимумов: чтобы не заказывать снова сразу после поставки
          'qty': max(1.0, p.minQty * 2 - qtyOf(p)),
          'unit': p.unit,
          'part_id': p.id,
          'comment': 'По списку «Нужно заказать»',
          'author': currentMaster,
        },
    ]);
    await refreshOps();
    return todo.length;
  }

  void setPurchaseStatus(PurchaseRequest p, PurchaseStatus status) {
    _save(() async {
      await db.from('purchase_requests').update({'status': status.dbName}).eq('id', p.id);
      await refreshOps();
    });
  }

  // ---------- Файлы: фото записей и документы станков (Storage, бакет files) ----------

  Future<void> uploadFile(String path, Uint8List bytes) async {
    await db.storage.from(filesBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeFor(path), upsert: true),
        );
  }

  /// Загружает документ станка: файл в Storage + строка в таблице documents
  Future<void> addDocument(Equipment e, String fileName, Uint8List bytes) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'bin';
    final path = 'equipment/${e.id}/${uuidV4()}.$ext';
    await uploadFile(path, bytes);
    await db.from('documents').insert({
      'equipment_id': e.id,
      'name': fileName,
      'ext': ext.toUpperCase(),
      'size_bytes': bytes.length,
      'path': path,
    });
    await loadAll();
  }

  Future<void> deleteDocument(DocumentFile d) async {
    if (d.id != null) await db.from('documents').delete().eq('id', d.id!);
    if (d.path.isNotEmpty) {
      try {
        await db.storage.from(filesBucket).remove([d.path]);
      } catch (e) {
        debugPrint('Файл не удалён из хранилища: $e');
      }
    }
    await loadAll();
  }

  // ---------- Уведомления (колокольчик) ----------

  /// Ключи прочитанных уведомлений (хранятся на устройстве)
  final Set<String> _read = {};
  static const _readPrefsKey = 'read_notices';

  Future<void> loadReadNotices() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _read
        ..clear()
        ..addAll(prefs.getStringList(_readPrefsKey) ?? []);
    } catch (e) {
      debugPrint('Не удалось загрузить прочитанные уведомления: $e');
    }
  }

  Future<void> _saveRead() async {
    // Забываем ключи уведомлений, которых уже нет, чтобы список не рос бесконечно
    _read.retainAll(notices().map((n) => n.key));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_readPrefsKey, _read.toList());
    } catch (e) {
      debugPrint('Не удалось сохранить прочитанные уведомления: $e');
    }
  }

  bool isRead(AppNotice n) => _read.contains(n.key);

  int get unreadCount => notices().where((n) => !isRead(n)).length;

  void markRead(AppNotice n) {
    if (!_read.add(n.key)) return;
    notifyListeners();
    _saveRead();
  }

  void markAllRead() {
    final before = _read.length;
    _read.addAll(notices().map((n) => n.key));
    if (_read.length == before) return;
    notifyListeners();
    _saveRead();
  }

  void clearError() {
    lastError = null;
    notifyListeners();
  }

  /// В ключе — суть события: если оно изменится (новый срок ТО, новая ошибка),
  /// уведомление снова станет непрочитанным.
  List<AppNotice> notices() {
    final list = <AppNotice>[];
    if (lastError != null) {
      list.add(AppNotice('error:$lastError', Icons.cloud_off, C.red, 'Ошибка сохранения', lastError!));
    }
    for (final e in equipment) {
      final days = daysToService(e);
      final next = nextService(e);
      final due = next == null ? '' : sqlDate(next);
      if (e.state == EquipmentState.stopped) continue; // законсервированное не напоминает о ТО
      if (e.state == EquipmentState.repair) {
        list.add(AppNotice('repair:${e.id}', Icons.build, C.red, 'В ремонте: ${e.title}',
            'Инв. № ${e.inventoryNumber}', e.id));
      } else if (days == null) {
        list.add(AppNotice('noservice:${e.id}', Icons.event_busy, C.yellow, 'ТО не проводилось: ${e.title}',
            'Внесите запись о плановом ТО', e.id));
      } else if (days < 0) {
        list.add(AppNotice('overdue:${e.id}:$due', Icons.event_busy, C.yellow, 'ТО просрочено: ${e.title}',
            'Просрочено на ${-days} дн.', e.id));
      } else if (days <= 7) {
        list.add(AppNotice('soon:${e.id}:$due', Icons.event, C.orange, 'Скоро ТО: ${e.title}',
            days == 0 ? 'Сегодня' : 'Через $days дн. — ${fmtDate(next!)}', e.id));
      }
    }
    for (final p in lowParts) {
      final left = fmtQty(qtyOf(p));
      list.add(AppNotice('lowstock:${p.id}:$left', Icons.inventory_2_outlined, C.orange, 'Заканчивается: ${p.name}',
          'Осталось $left ${p.unit}, минимум ${fmtQty(p.minQty)} ${p.unit}', null, p.id));
    }
    return list;
  }

  EquipmentTemplate addTemplate(String title) {
    final t = EquipmentTemplate(id: uuidV4(), title: title, defaultName: title);
    templates.add(t);
    notifyListeners();
    _save(() async {
      await db.from('templates').insert({
        'id': t.id,
        'title': t.title,
        'default_name': t.defaultName,
        'interval_days': t.intervalDays,
      });
    });
    return t;
  }

  void addCriterion(EquipmentTemplate t, Criterion c) {
    c.id ??= uuidV4();
    t.criteria.add(c);
    notifyListeners();
    final position = t.criteria.length;
    _save(() async {
      await db.from('criteria').insert({
        'id': c.id,
        'template_id': t.id,
        'name': c.name,
        'type': c.type.name,
        'unit': c.unit,
        'required': c.required,
        'position': position,
      });
    });
  }

  void removeCriterion(EquipmentTemplate t, Criterion c) {
    t.criteria.remove(c);
    notifyListeners();
    final id = c.id;
    if (id == null) return;
    _save(() async {
      await db.from('criteria').delete().eq('id', id);
    });
  }

  void setRequired(Criterion c, bool value) {
    c.required = value;
    notifyListeners();
    final id = c.id;
    if (id == null) return;
    _save(() async {
      await db.from('criteria').update({'required': value}).eq('id', id);
    });
  }
}

final store = AppStore();

/// Текст и цвет статуса для списка и паспорта
(String, Color) statusInfo(Equipment e) => switch (store.status(e)) {
      DisplayStatus.ok => ('Работает', C.green),
      DisplayStatus.needService => (store.lastService(e) == null ? 'Нужно ТО' : 'ТО просрочено', C.yellow),
      DisplayStatus.repair => ('В ремонте', C.red),
      DisplayStatus.stopped => ('Законсервирован', C.muted),
    };

void openPassport(BuildContext context, Equipment e) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => PassportScreen(equipmentId: e.id)));
}

void showSoon(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}