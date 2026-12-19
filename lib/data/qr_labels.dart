part of '../main.dart';

// ============================================================
// QR-КОДЫ: экран с QR станка и печать наклеек (PDF)
// В QR зашит id оборудования — сканер по нему открывает паспорт.
// ============================================================

/// Печать (или сохранение в PDF) листа наклеек A4: по 3 в ряд, по 4 ряда.
Future<void> printQrLabels(BuildContext context, List<Equipment> list) async {
  if (list.isEmpty) {
    showSoon(context, 'Нет оборудования для печати');
    return;
  }
  try {
    final doc = await _buildLabelsPdf(list);
    await Printing.layoutPdf(
      name: list.length == 1 ? 'QR ${list.first.inventoryNumber}' : 'QR-наклейки ТехЛайт',
      onLayout: (_) async => doc,
    );
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось подготовить печать: $e');
  }
}

/// Отправить PDF с наклейками (Telegram, почта и т.п.) — удобно с телефона
Future<void> shareQrLabels(BuildContext context, List<Equipment> list) async {
  try {
    final doc = await _buildLabelsPdf(list);
    await Printing.sharePdf(
      bytes: doc,
      filename: list.length == 1 ? 'QR_${list.first.inventoryNumber}.pdf' : 'QR_naklejki.pdf',
    );
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось создать файл: $e');
  }
}

Future<Uint8List> _buildLabelsPdf(List<Equipment> list) async {
  // Шрифт с кириллицей (скачивается один раз, нужен интернет)
  final regular = await PdfGoogleFonts.robotoRegular();
  final bold = await PdfGoogleFonts.robotoBold();
  final orange = PdfColor.fromInt(C.orange.toARGB32());

  final doc = pw.Document(title: 'QR-наклейки', author: 'ТехЛайт');
  const perRow = 3;

  pw.Widget label(Equipment e) => pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey600, width: 0.6, style: pw.BorderStyle.dashed),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text('Тех', style: pw.TextStyle(font: bold, fontSize: 9)),
                pw.Text('Лайт', style: pw.TextStyle(font: bold, fontSize: 9, color: orange)),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: qrData(e),
              width: 120,
              height: 120,
            ),
            pw.SizedBox(height: 6),
            pw.Text(e.inventoryNumber, style: pw.TextStyle(font: bold, fontSize: 14)),
            pw.SizedBox(height: 2),
            pw.Text(
              e.title,
              maxLines: 2,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(font: regular, fontSize: 9),
            ),
          ],
        ),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (_) => [
        pw.Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in list)
              pw.SizedBox(
                width: (PdfPageFormat.a4.width - 48 - 10 * (perRow - 1)) / perRow,
                child: label(e),
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// Печать наклеек позиций склада: они меньше станочных — по 5 в ряд, чтобы клеить на полки и ячейки
Future<void> printPartLabels(BuildContext context, List<Part> list) async {
  if (list.isEmpty) {
    showSoon(context, 'Нет позиций для печати');
    return;
  }
  try {
    final doc = await _buildPartLabelsPdf(list);
    await Printing.layoutPdf(
      name: list.length == 1 ? 'QR ${list.first.name}' : 'QR-наклейки склада',
      onLayout: (_) async => doc,
    );
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось подготовить печать: $e');
  }
}

Future<void> sharePartLabels(BuildContext context, List<Part> list) async {
  try {
    await Printing.sharePdf(bytes: await _buildPartLabelsPdf(list), filename: 'QR_sklad.pdf');
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось создать файл: $e');
  }
}

Future<Uint8List> _buildPartLabelsPdf(List<Part> list) async {
  final regular = await PdfGoogleFonts.robotoRegular();
  final bold = await PdfGoogleFonts.robotoBold();
  final doc = pw.Document(title: 'QR-наклейки склада', author: 'ТехЛайт');
  const perRow = 5;

  pw.Widget label(Part p) => pw.Container(
        padding: const pw.EdgeInsets.all(5),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey600, width: 0.6, style: pw.BorderStyle.dashed),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: partQrData(p), width: 72, height: 72),
            pw.SizedBox(height: 3),
            pw.Text(
              p.name,
              maxLines: 2,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(font: bold, fontSize: 7),
            ),
            if (p.article.isNotEmpty)
              pw.Text(p.article, maxLines: 1, style: pw.TextStyle(font: regular, fontSize: 6.5)),
            if (p.location.isNotEmpty)
              pw.Text(p.location, maxLines: 1, style: pw.TextStyle(font: regular, fontSize: 6.5)),
          ],
        ),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (_) => [
        pw.Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in list)
              pw.SizedBox(
                width: (PdfPageFormat.a4.width - 48 - 6 * (perRow - 1)) / perRow,
                child: label(p),
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// Экран «QR-код позиции»: крупный код + печать / отправка наклейки
class PartQrScreen extends StatelessWidget {
  final Part part;

  const PartQrScreen({super.key, required this.part});

  @override
  Widget build(BuildContext context) {
    final p = part;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            DetailTopBar(caption: p.article.isEmpty ? 'QR-код позиции' : 'QR-код · ${p.article}'),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
              child: Text(p.name, style: cond(27)),
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.line)),
                child: QrImageView(data: partQrData(p), size: 240, backgroundColor: Colors.white),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Приклейте наклейку на полку или ячейку. Сканер в приложении откроет карточку позиции, '
              'а в форме записи журнала добавит её в запчасти.',
              textAlign: TextAlign.center,
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: OrangeButton(
                label: 'Печать наклейки',
                icon: Icons.print_outlined,
                onPressed: () => printPartLabels(context, [p]),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: C.ink,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: C.line),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                ),
                onPressed: () => sharePartLabels(context, [p]),
                icon: Icon(Icons.share_outlined, color: C.orange),
                label: Text('Отправить PDF', style: cond(17)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Экран «QR-код станка»: крупный код + печать / отправка наклейки
class QrScreen extends StatelessWidget {
  final Equipment equipment;

  const QrScreen({super.key, required this.equipment});

  @override
  Widget build(BuildContext context) {
    final e = equipment;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            DetailTopBar(caption: 'QR-код · ${e.inventoryNumber}'),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
              child: Text(e.title, style: cond(27)),
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: C.line)),
                child: Column(
                  children: [
                    QrImageView(data: qrData(e), size: 240, backgroundColor: Colors.white),
                    const SizedBox(height: 8),
                    Text(e.inventoryNumber, style: cond(22)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Распечатайте наклейку и приклейте на корпус оборудования. '
              'Мастер сканирует её телефоном и сразу попадает в паспорт.',
              textAlign: TextAlign.center,
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: OrangeButton(
                label: 'Печать наклейки',
                icon: Icons.print_outlined,
                onPressed: () => printQrLabels(context, [e]),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: C.ink,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: C.line),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                ),
                onPressed: () => shareQrLabels(context, [e]),
                icon: Icon(Icons.share_outlined, color: C.orange),
                label: Text('Отправить PDF', style: cond(17)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
