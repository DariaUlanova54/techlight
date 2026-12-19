part of '../main.dart';

// ============================================================
// МОДЕЛИ ДАННЫХ
// ============================================================

enum WorkType { maintenance, repair, inspection, breakdown }

extension WorkTypeX on WorkType {
  String get label => switch (this) {
        WorkType.maintenance => 'Плановое ТО',
        WorkType.repair => 'Ремонт',
        WorkType.inspection => 'Осмотр',
        WorkType.breakdown => 'Поломка',
      };

  Color get color => switch (this) {
        WorkType.maintenance => C.green,
        WorkType.repair => C.ink,
        WorkType.inspection => C.muted,
        WorkType.breakdown => C.red,
      };

  IconData get icon => switch (this) {
        WorkType.maintenance => Icons.event_available,
        WorkType.repair => Icons.build,
        WorkType.inspection => Icons.search,
        WorkType.breakdown => Icons.report_problem,
      };
}

enum EquipmentState { working, repair, stopped }

extension EquipmentStateX on EquipmentState {
  String get label => switch (this) {
        EquipmentState.working => 'Работает',
        EquipmentState.repair => 'В ремонте',
        EquipmentState.stopped => 'Законсервирован',
      };
}

enum DisplayStatus { ok, needService, repair, stopped }

/// Тип значения критерия паспорта
enum CriterionType { text, number, date, list }

extension CriterionTypeX on CriterionType {
  String get label => switch (this) {
        CriterionType.text => 'Текст',
        CriterionType.number => 'Число',
        CriterionType.date => 'Дата',
        CriterionType.list => 'Список',
      };
}

/// Критерий паспорта: какое поле нужно заполнить (например, «Мощность, кВт»)
class Criterion {
  String? id;
  String name;
  CriterionType type;
  String unit;
  bool required;

  Criterion(this.name, {this.id, this.type = CriterionType.text, this.unit = '', this.required = false});

  String get label => unit.isEmpty ? name : '$name, $unit';
  String get description => unit.isEmpty ? type.label : '${type.label} · $unit';
}

/// Шаблон паспорта для типа оборудования
class EquipmentTemplate {
  final String id;
  final String title;
  final String defaultName;
  final int intervalDays;
  final List<Criterion> criteria;

  EquipmentTemplate({
    required this.id,
    required this.title,
    required this.defaultName,
    this.intervalDays = 180,
    List<Criterion>? criteria,
  }) : criteria = criteria ?? [];
}

class DocumentFile {
  final String name;
  final String ext;
  final String meta;
  final String? id;
  final String path; // путь файла в Storage (бакет files); пусто — файл не загружен

  const DocumentFile(this.name, this.ext, this.meta, {this.id, this.path = ''});

  bool get isImage => const ['JPG', 'JPEG', 'PNG', 'WEBP', 'HEIC'].contains(ext.toUpperCase());
}

/// Паспорт станка
class Equipment {
  final String id; // зашивается в QR-код
  final String templateId;
  final String name;
  final String model;
  final String inventoryNumber;
  final String workshop;
  final String manufacturer;
  final String serialNumber;
  final int? year;
  final String location;
  final String responsible;
  final int intervalDays;
  EquipmentState state;
  final Map<String, String> values; // значения критериев типа
  final List<DocumentFile> documents;

  Equipment({
    required this.id,
    required this.templateId,
    required this.name,
    required this.model,
    required this.inventoryNumber,
    required this.workshop,
    this.manufacturer = '',
    this.serialNumber = '',
    this.year,
    this.location = '',
    this.responsible = '',
    this.intervalDays = 180,
    this.state = EquipmentState.working,
    Map<String, String>? values,
    List<DocumentFile>? documents,
  })  : values = values ?? {},
        documents = documents ?? [];

  String get title => '$name $model';
}

/// Уведомление в колокольчике
class AppNotice {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? equipmentId; // если задан — по нажатию открывается паспорт
  final String key; // уникальный ключ: по нему помним, что уведомление прочитано
  final String? partId; // если задан — по нажатию открывается карточка позиции склада

  const AppNotice(this.key, this.icon, this.color, this.title, this.subtitle, [this.equipmentId, this.partId]);
}

/// Наряд по графику ППР: создаётся и закрывается автоматически
class WorkOrder {
  final String id;
  final String equipmentId;
  final DateTime plannedDate;
  final bool done;
  final String? recordId; // запись журнала, закрывшая наряд

  const WorkOrder({required this.id, required this.equipmentId, required this.plannedDate, this.done = false, this.recordId});

  bool get overdue => !done && dateOnly(plannedDate).isBefore(dateOnly(DateTime.now()));

  (String, Color) get statusInfo => done
      ? ('Выполнен', C.green)
      : (overdue ? ('Просрочен', C.red) : ('Запланирован', C.ink));
}

/// Шаблон чек-листа обхода
class ChecklistTemplate {
  final String id;
  final String title;
  final List<String> items;

  const ChecklistTemplate({required this.id, required this.title, required this.items});
}

/// Ответ на пункт чек-листа: норма или замечание
class ChecklistAnswer {
  final String name;
  final bool ok;
  final String note;

  const ChecklistAnswer(this.name, this.ok, [this.note = '']);

  Map<String, dynamic> toJson() => {'name': name, 'ok': ok, 'note': note};
}

/// Пройденный обход: заполняется на телефоне, смотрится и на ПК
class ChecklistRun {
  final String id;
  final String? equipmentId;
  final String title;
  final List<ChecklistAnswer> answers;
  final String author;
  final DateTime createdAt;

  const ChecklistRun({
    required this.id,
    required this.equipmentId,
    required this.title,
    required this.answers,
    required this.author,
    required this.createdAt,
  });

  int get defects => answers.where((a) => !a.ok).length;
}

class Supplier {
  final String id;
  final String name;
  final String contact;
  final String phone;
  final String email;
  final String note;

  const Supplier({required this.id, required this.name, this.contact = '', this.phone = '', this.email = '', this.note = ''});
}

/// Статус заявки на закупку. created — потому что new занято в Dart; в базе — 'new'
enum PurchaseStatus { created, approved, ordered, received, rejected }

extension PurchaseStatusX on PurchaseStatus {
  String get dbName => this == PurchaseStatus.created ? 'new' : name;

  String get label => switch (this) {
        PurchaseStatus.created => 'Новая',
        PurchaseStatus.approved => 'Согласована',
        PurchaseStatus.ordered => 'Заказана',
        PurchaseStatus.received => 'Получена',
        PurchaseStatus.rejected => 'Отклонена',
      };

  Color get color => switch (this) {
        PurchaseStatus.created => C.ink,
        PurchaseStatus.approved => C.yellow,
        PurchaseStatus.ordered => C.yellow,
        PurchaseStatus.received => C.green,
        PurchaseStatus.rejected => C.muted,
      };

  bool get open => this == PurchaseStatus.created || this == PurchaseStatus.approved || this == PurchaseStatus.ordered;
}

class PurchaseRequest {
  final String id;
  final int number;
  final String? partId;
  final String itemName;
  final double qty;
  final String unit;
  final String? supplierId;
  final PurchaseStatus status;
  final String comment;
  final String author;
  final DateTime createdAt;

  const PurchaseRequest({
    required this.id,
    required this.number,
    required this.itemName,
    required this.qty,
    required this.unit,
    required this.status,
    required this.createdAt,
    this.partId,
    this.supplierId,
    this.comment = '',
    this.author = '',
  });
}

/// Вид движения по складу. returned — потому что return занято в Dart; в базе — 'return'
enum MovementType { receipt, issue, returned, writeoff, adjust }

extension MovementTypeX on MovementType {
  String get dbName => this == MovementType.returned ? 'return' : name;

  String get label => switch (this) {
        MovementType.receipt => 'Приход',
        MovementType.issue => 'Выдача',
        MovementType.returned => 'Возврат',
        MovementType.writeoff => 'Списание',
        MovementType.adjust => 'Корректировка',
      };

  Color get color => switch (this) {
        MovementType.receipt => C.green,
        MovementType.issue => C.ink,
        MovementType.returned => C.green,
        MovementType.writeoff => C.red,
        MovementType.adjust => C.muted,
      };

  IconData get icon => switch (this) {
        MovementType.receipt => Icons.add_box_outlined,
        MovementType.issue => Icons.outbox_outlined,
        MovementType.returned => Icons.undo,
        MovementType.writeoff => Icons.delete_sweep_outlined,
        MovementType.adjust => Icons.tune,
      };
}

/// Позиция склада: запчасть или расходник. Остаток не хранится здесь — он считается из движений
class Part {
  final String id; // зашивается в QR-код
  final String name;
  final String article;
  final String unit;
  final String category;
  final String location;
  final double minQty;
  final double lastPrice; // цена последнего прихода
  final String photoPath;

  const Part({
    required this.id,
    required this.name,
    this.article = '',
    this.unit = 'шт',
    this.category = '',
    this.location = '',
    this.minQty = 0,
    this.lastPrice = 0,
    this.photoPath = '',
  });
}

/// Движение по складу. qty со знаком: приход и возврат — плюс, выдача и списание — минус
class StockMovement {
  final String id;
  final String partId;
  final MovementType type;
  final double qty;
  final double price; // цена за единицу (при расходе из нескольких партий — средняя)
  final double amount; // сумма движения, без знака
  final String? equipmentId;
  final String? recordId;
  final String docNo;
  final String supplier;
  final String reason;
  final List<String> photos;
  final String author;
  final DateTime createdAt;

  const StockMovement({
    required this.id,
    required this.partId,
    required this.type,
    required this.qty,
    required this.price,
    required this.amount,
    required this.createdAt,
    this.equipmentId,
    this.recordId,
    this.docNo = '',
    this.supplier = '',
    this.reason = '',
    this.photos = const [],
    this.author = '',
  });
}

/// Запись в журнале ТО
class MaintenanceRecord {
  String? id; // id строки в базе (у только что созданной записи появляется после сохранения)
  final String? createdBy; // кто создал (id пользователя); у старых и гостевых записей пусто
  DateTime? editedAt; // когда запись последний раз исправляли
  String editedBy; // кто исправил
  final String equipmentId;
  final DateTime date;
  final WorkType type;
  final String unit; // узел станка
  final String description;
  final String parts;
  final String master;
  final double downtimeHours;
  final String comment;
  final double partsCost; // стоимость запчастей, ₽
  final List<String> photos; // пути фото в Storage (бакет files)

  MaintenanceRecord({
    this.id,
    this.createdBy,
    this.editedAt,
    this.editedBy = '',
    required this.equipmentId,
    required this.date,
    required this.type,
    required this.description,
    this.unit = '',
    this.parts = '',
    this.master = '',
    this.downtimeHours = 0,
    this.comment = '',
    this.partsCost = 0,
    this.photos = const [],
  });
}

