part of '../main.dart';

// ============================================================
// ОБЩИЕ ВИДЖЕТЫ
// ============================================================

/// Узкий экран (телефон)?
bool isNarrow(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Широкий экран (большой монитор ПК): дополнительные колонки и раскладка в два столбца
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1100;

/// Максимальная ширина содержимого на больших мониторах — чтобы строки не растягивались на весь экран
const maxContentWidth = 1440.0;

/// Иконка по типу оборудования (по названию шаблона)
IconData equipmentIconData(Equipment e) {
  final t = '${store.templateById(e.templateId).title} ${e.name}'.toLowerCase();
  if (t.contains('токар')) return Icons.settings_input_component_outlined;
  if (t.contains('фрез')) return Icons.precision_manufacturing_outlined;
  if (t.contains('сверл')) return Icons.hardware_outlined;
  if (t.contains('шлиф')) return Icons.blur_circular_outlined;
  if (t.contains('пресс')) return Icons.compress;
  if (t.contains('свар')) return Icons.local_fire_department_outlined;
  if (t.contains('компрес') || t.contains('насос')) return Icons.air;
  if (t.contains('кран') || t.contains('погруз')) return Icons.forklift;
  return Icons.precision_manufacturing_outlined;
}

/// Квадратик с иконкой станка (список оборудования, паспорт)
class EquipmentIcon extends StatelessWidget {
  final Equipment equipment;
  final double size;

  const EquipmentIcon({super.key, required this.equipment, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.line)),
      child: Center(child: Icon(equipmentIconData(equipment), size: size * 0.55, color: C.ink)),
    );
  }
}

/// Шапка вкладок: название завода, дата и крупный заголовок между линиями.
/// На телефоне всё переносится в две строки, чтобы ничего не вылезало за экран.
class PageHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final String? note; // ПК: пояснение рядом с заголовком, например «24 ед.»

  const PageHeader({super.key, required this.title, this.trailing, this.note});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title, style: cond(30)),
        if (note != null) ...[
          const SizedBox(width: 10),
          Text(note!, style: body(14, color: C.muted)),
        ],
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

/// Верхняя строка внутренних экранов: кнопка «назад» и подпись
class DetailTopBar extends StatelessWidget {
  final String caption;
  final IconData icon;
  final bool dark;
  final Widget? trailing;

  const DetailTopBar({
    super.key,
    required this.caption,
    this.icon = Icons.chevron_left,
    this.dark = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SquareIconButton(
          icon: icon,
          tooltip: 'Назад',
          dark: dark,
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            caption.toUpperCase(),
            style: caps(color: dark ? const Color(0xFFB8BEC6) : C.muted),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class SquareIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled; // оранжевая кнопка
  final bool dark; // для тёмного экрана сканера

  const SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
    this.dark = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = filled ? C.orange : (dark ? Colors.white12 : Colors.white);
    final fg = filled || dark ? Colors.white : C.ink;

    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: filled || dark ? BorderSide.none : const BorderSide(color: C.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.zero,
            onTap: onPressed,
            child: Icon(icon, size: 22, color: fg),
          ),
        ),
      ),
    );
  }
}

class OrangeButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final Color? color; // иначе основной цвет

  const OrangeButton({super.key, required this.label, required this.onPressed, this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: color ?? C.orange,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
          Text(label, style: cond(17, color: Colors.white)),
        ],
      ),
    );
  }
}

class DateButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;

  const DateButton({super.key, required this.text, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        alignment: Alignment.centerLeft,
        backgroundColor: Colors.white,
        foregroundColor: C.ink,
        side: const BorderSide(color: C.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      onPressed: onPressed,
      icon: Icon(Icons.calendar_today_outlined, color: C.orange, size: 20),
      label: Text(text, style: body(15)),
    );
  }
}

class WhiteBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const WhiteBox({super.key, required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    // Material вместо Container — иначе подсветка при наведении не видна
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: C.line),
        borderRadius: BorderRadius.zero,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Выделенный блок: белый, в тонкой сплошной рамке
class DashedBox extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  const DashedBox({
    super.key,
    required this.child,
    this.color = C.line,
    this.padding = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    final side = BorderSide(color: color);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        // на ПК у цветной плашки усиленная левая грань
        border: Border(
          top: side,
          right: side,
          bottom: side,
          left: color != C.line ? BorderSide(color: color, width: 3) : side,
        ),
      ),
      child: child,
    );
  }
}

const aiModule = ModuleGate(
  module: 'ai',
  title: 'ИИ-отчёты',
  text: 'Отчёты с выводами и рекомендациями по журналу ТО и чат с ИИ.',
  child: AiReportScreen(),
);

const purchasesModule = ModuleGate(
  module: 'purchases',
  title: 'Закупки',
  text: 'Заявки на закупку запчастей и справочник поставщиков.',
  child: PurchasesPage(),
);

/// Отступы содержимого вкладок
EdgeInsets pagePadding(BuildContext context) =>
    isNarrow(context) ? const EdgeInsets.fromLTRB(12, 12, 12, 16) : const EdgeInsets.fromLTRB(28, 22, 28, 24);

/// ПК: окно достаточно широкое для таблицы с дополнительными столбцами
bool pcWideTable(BuildContext context) => isPcUi && MediaQuery.sizeOf(context).width >= 1000;

/// ПК: карточка показателя. hot — главная карточка, залитая основным цветом
class PcKpiCard extends StatelessWidget {
  final String value;
  final String label;
  final String? note;
  final Color? noteColor;
  final bool hot;
  final VoidCallback? onTap;

  const PcKpiCard({
    super.key,
    required this.value,
    required this.label,
    this.note,
    this.noteColor,
    this.hot = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = hot ? Colors.white : C.ink;
    return Material(
      color: hot ? C.orange : Colors.white,
      shape: RoundedRectangleBorder(side: BorderSide(color: hot ? C.orange : C.line)),
      child: InkWell(
        hoverColor: C.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: cond(30, color: fg)),
              const SizedBox(height: 2),
              Text(label, style: body(14, color: hot ? Colors.white : C.muted)),
              if (note != null) ...[
                const SizedBox(height: 10),
                Text(note!, style: body(12, color: hot ? Colors.white : (noteColor ?? C.muted))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// ПК: ряд карточек одинаковой высоты
Widget pcKpiRow(List<Widget> cards) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );

class OutlineTag extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const OutlineTag({super.key, required this.text, required this.color, this.icon});

  /// Тег вида работ с иконкой
  factory OutlineTag.work(WorkType t) => OutlineTag(text: t.label, color: t.color, icon: t.icon);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(border: Border.all(color: color)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 5)],
          Text(text.toUpperCase(), style: caps(size: 12, color: color)),
        ],
      ),
    );
  }
}

class SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const SelectChip({super.key, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? C.ink : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: selected ? C.ink : C.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(label, style: cond(15, color: selected ? Colors.white : C.ink)),
        ),
      ),
    );
  }
}

class StatCell extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const StatCell({super.key, required this.value, required this.label, this.color = C.ink});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: cond(24, color: color)),
            Text(label, style: body(12, color: C.muted)),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;

  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: Text(text, style: cond(20)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String note;

  const SectionHeader({super.key, required this.title, required this.note});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: Text(title, style: cond(20))),
          Text(note, style: body(12, color: C.muted)),
        ],
      ),
    );
  }
}

/// Платный модуль: если он не подключён, вместо экрана — предложение подключить
class ModuleGate extends StatelessWidget {
  final String module;
  final String title;
  final String text;
  final Widget child;

  const ModuleGate({super.key, required this.module, required this.title, required this.text, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.isModuleEnabled(module)) return child;
        return ListView(
          padding: pagePadding(context),
          children: [
            PageHeader(title: title),
            EmptyState(
              icon: Icons.lock_outline,
              title: 'Дополнительный модуль',
              text: '$text Подключается за отдельную плату — обратитесь к разработчику.',
            ),
          ],
        );
      },
    );
  }
}

/// Метка у записи, которая ещё не попала в базу
class PendingLabel extends StatelessWidget {
  const PendingLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 14, color: C.yellow),
          const SizedBox(width: 4),
          Text('ожидает отправки', style: body(12, color: C.yellow)),
        ],
      ),
    );
  }
}

class InfoTable extends StatelessWidget {
  final List<(String, String)> rows;

  const InfoTable({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    return WhiteBox(
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              decoration: BoxDecoration(
                border: i == rows.length - 1 ? null : const Border(bottom: BorderSide(color: C.lineSoft)),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 140,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: const BoxDecoration(border: Border(right: BorderSide(color: C.lineSoft))),
                      child: Text(rows[i].$1, style: body(14, color: C.muted)),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Text(
                          rows[i].$2.isEmpty ? '—' : rows[i].$2,
                          style: body(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ширина, начиная с которой запись журнала раскладывается по столбцам
const recordWideFrom = 760.0;

/// Заголовки столбцов журнала (показываются только на широком экране)
class RecordHeader extends StatelessWidget {
  final bool showEquipment;

  const RecordHeader({super.key, this.showEquipment = false});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < recordWideFrom) return const SizedBox.shrink();
      Widget h(String t) => Text(t, style: caps(size: 12));
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
        child: Row(
          children: [
            SizedBox(width: 110, child: h('ДАТА')),
            Expanded(flex: 3, child: h(showEquipment ? 'ОБОРУДОВАНИЕ' : 'ВИД РАБОТ')),
            const SizedBox(width: 16),
            Expanded(flex: 5, child: h('ЧТО СДЕЛАНО')),
            const SizedBox(width: 16),
            Expanded(flex: 3, child: h('ИСПОЛНИТЕЛЬ · ПРОСТОЙ')),
            const SizedBox(width: 24),
          ],
        ),
      );
    });
  }
}

class RecordRow extends StatelessWidget {
  final MaintenanceRecord record;
  final bool showEquipment;

  const RecordRow({super.key, required this.record, this.showEquipment = false});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= recordWideFrom ? _wide(context) : _compact(context),
    );
  }

  void _open(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => RecordScreen(record: record)));

  /// Широкий экран: дата | оборудование и вид работ | что сделано | исполнитель и простой
  Widget _wide(BuildContext context) {
    final r = record;
    final eq = store.tryById(r.equipmentId);
    return InkWell(
      hoverColor: C.hover,
      onTap: () => _open(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 110, child: Text(fmtDate(r.date), style: mono(15, color: C.muted))),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showEquipment) ...[
                    Text(eq?.title ?? '—', style: cond(16)),
                    if (eq != null) Text('Инв. № ${eq.inventoryNumber}', style: body(12, color: C.muted)),
                    const SizedBox(height: 5),
                  ],
                  OutlineTag.work(r.type),
                  if (store.isPending(r)) const PendingLabel(),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.description, style: body(14)),
                  if (r.parts.isNotEmpty)
                    Text(
                      'Запчасти: ${r.parts}${r.partsCost > 0 ? ' (${fmtMoney(r.partsCost)})' : ''}',
                      style: body(13, color: C.muted),
                    ),
                  if (r.comment.isNotEmpty)
                    Text('Комментарий: ${r.comment}',
                        style: body(13, color: C.muted).copyWith(fontStyle: FontStyle.italic)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.master.isEmpty ? '—' : r.master, style: body(14)),
                  if (r.unit.isNotEmpty) Text('Узел: ${r.unit}', style: body(13, color: C.muted)),
                  if (r.downtimeHours > 0)
                    Text('Простой ${fmtDowntime(r.downtimeHours)}', style: body(13, color: C.orangeDark)),
                ],
              ),
            ),
            const SizedBox(width: 24, child: Icon(Icons.chevron_right, color: C.muted)),
          ],
        ),
      ),
    );
  }

  /// Телефон: как раньше — всё в одну колонку
  Widget _compact(BuildContext context) {
    final r = record;
    final meta = [
      r.master,
      r.unit,
      if (r.downtimeHours > 0) 'простой ${fmtDowntime(r.downtimeHours)}',
    ].where((s) => s.isNotEmpty).join(' · ');

    return InkWell(
      hoverColor: C.hover,
      onTap: () => _open(context),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(fmtShort(r.date), style: mono(15, color: C.muted)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlineTag.work(r.type),
                if (store.isPending(r)) const PendingLabel(),
                const SizedBox(height: 4),
                if (showEquipment)
                  Text(store.tryById(r.equipmentId)?.title ?? '—', style: cond(16)),
                Text(r.description, style: body(14)),
                if (r.parts.isNotEmpty)
                  Text(
                    'Запчасти: ${r.parts}${r.partsCost > 0 ? ' (${fmtMoney(r.partsCost)})' : ''}',
                    style: body(13, color: C.muted),
                  ),
                if (r.comment.isNotEmpty)
                  Text('Комментарий: ${r.comment}', style: body(13, color: C.muted).copyWith(fontStyle: FontStyle.italic)),
                if (meta.isNotEmpty) Text(meta, style: body(12, color: C.muted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: C.muted),
        ],
      ),
      ),
    );
  }
}

