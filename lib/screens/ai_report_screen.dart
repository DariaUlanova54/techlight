part of '../main.dart';

// ============================================================
// ИИ-АНАЛИТИКА: администратор выбирает период и (по желанию) задаёт вопрос,
// серверная функция ai-report считает показатели и просит нейросеть написать отчёт.
// Ключ от нейросети хранится только на сервере Supabase.
// ============================================================

class AiReport {
  final String id;
  final DateTime createdAt;
  final DateTime from;
  final DateTime to;
  final String workshop;
  final String question;
  final String content;
  final String model;
  final String author;

  const AiReport({
    required this.id,
    required this.createdAt,
    required this.from,
    required this.to,
    required this.workshop,
    required this.question,
    required this.content,
    required this.model,
    required this.author,
  });

  factory AiReport.fromRow(Map<String, dynamic> r) => AiReport(
        id: r['id'],
        createdAt: DateTime.parse(r['created_at']).toLocal(),
        from: DateTime.parse(r['period_from']),
        to: DateTime.parse(r['period_to']),
        workshop: r['workshop'] ?? '',
        question: r['question'] ?? '',
        content: r['content'] ?? '',
        model: r['model'] ?? '',
        author: r['author'] ?? '',
      );

  String get periodLabel => '${fmtDate(from)} — ${fmtDate(to)}';
  String get title => workshop.isEmpty ? 'Отчёт за $periodLabel' : 'Отчёт за $periodLabel · $workshop';
}

Future<List<AiReport>> loadAiReports() async {
  final rows = await db.from('ai_reports').select().order('created_at', ascending: false).limit(50);
  return rows.map(AiReport.fromRow).toList();
}

/// Вызов серверной функции ai-report. Бросает ошибку с понятным текстом.
Future<AiReport> requestAiReport({
  required DateTime from,
  required DateTime to,
  String workshop = '',
  String question = '',
}) async {
  try {
    final res = await db.functions.invoke('ai-report', body: {
      'from': sqlDate(from),
      'to': sqlDate(to),
      'workshop': workshop,
      'question': question,
    });
    final data = res.data;
    if (data is Map && data['error'] != null) throw Exception(data['error']);
    return AiReport.fromRow((data as Map).cast<String, dynamic>());
  } on FunctionException catch (e) {
    final d = e.details;
    if (d is Map && d['error'] != null) throw Exception(d['error']);
    throw Exception('Ошибка сервера (${e.status}). Проверьте, что функция ai-report создана.');
  }
}

class AiReportScreen extends StatefulWidget {
  const AiReportScreen({super.key});

  @override
  State<AiReportScreen> createState() => _AiReportScreenState();
}

class _AiReportScreenState extends State<AiReportScreen> {
  static const _periods = {7: '7 дней', 30: '30 дней', 90: '3 месяца', 365: 'Год'};

  int _days = 30;
  String _workshop = '';
  final _question = TextEditingController();
  bool _busy = false;
  String? _error;
  AiReport? _result;
  List<AiReport> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final list = await loadAiReports();
      if (mounted) setState(() => _history = list);
    } catch (e) {
      debugPrint('Не удалось загрузить историю ИИ-отчётов: $e');
    }
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final to = dateOnly(DateTime.now());
      final r = await requestAiReport(
        from: to.subtract(Duration(days: _days - 1)),
        to: to,
        workshop: _workshop,
        question: _question.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _result = r;
        _history = [r, ..._history];
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workshops = store.equipment.map((e) => e.workshop).where((w) => w.isNotEmpty).toSet().toList()..sort();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: pagePadding(context),
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: C.orange, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text('ИИ-отчёты', style: cond(30))),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Сервер считает точные показатели журнала, нейросеть пишет выводы и рекомендации.',
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 14),
            const AiAskBox(),
            const SizedBox(height: 18),
            Text('ПЕРИОД', style: caps()),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _periods.entries)
                  SelectChip(label: p.value, selected: _days == p.key, onTap: () => setState(() => _days = p.key)),
              ],
            ),
            if (workshops.length > 1) ...[
              const SizedBox(height: 14),
              Text('ЦЕХ', style: caps()),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SelectChip(label: 'Все', selected: _workshop.isEmpty, onTap: () => setState(() => _workshop = '')),
                  for (final w in workshops)
                    SelectChip(label: w, selected: _workshop == w, onTap: () => setState(() => _workshop = w)),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _question,
              minLines: 1,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Вопрос к ИИ (необязательно)',
                hintText: 'Например: почему участились поломки? Что ремонтировать в первую очередь?',
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 52,
              child: _busy
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: C.orange),
                        ),
                        const SizedBox(width: 12),
                        Flexible(child: Text('ИИ анализирует журнал… до минуты', style: body(15))),
                      ],
                    )
                  : OrangeButton(label: 'Сформировать отчёт', icon: Icons.auto_awesome, onPressed: _generate),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              WhiteBox(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, color: C.red),
                    const SizedBox(width: 10),
                    Expanded(child: SelectableText(_error!, style: body(14, color: C.red))),
                  ],
                ),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 18),
              AiReportCard(report: _result!),
            ],
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 22),
              SectionHeader(title: 'История отчётов', note: '${_history.length}'),
              WhiteBox(
                child: Column(
                  children: [
                    for (final r in _history)
                      InkWell(
                        hoverColor: C.hover,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => AiReportViewScreen(report: r)),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
                          child: Row(
                            children: [
                              Icon(Icons.description_outlined, color: C.orange, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.title, style: cond(16)),
                                    Text(
                                      [
                                        'создан ${fmtDate(r.createdAt)} ${two(r.createdAt.hour)}:${two(r.createdAt.minute)}',
                                        if (r.question.isNotEmpty) '«${r.question}»',
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: body(12, color: C.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right, color: C.muted),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Отдельный экран для отчёта из истории
class AiReportViewScreen extends StatelessWidget {
  final AiReport report;

  const AiReportViewScreen({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final pad = isNarrow(context) ? 16.0 : 36.0;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 24),
          children: [
            const DetailTopBar(caption: 'ИИ-отчёт'),
            const SizedBox(height: 14),
            AiReportCard(report: report),
          ],
        ),
      ),
    );
  }
}

/// Карточка отчёта: заголовок, кнопки «Копировать» и «PDF», текст
class AiReportCard extends StatelessWidget {
  final AiReport report;

  const AiReportCard({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    return WhiteBox(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(report.title, style: cond(20)),
          const SizedBox(height: 4),
          Text(
            [
              'Сформирован ${fmtDate(report.createdAt)}',
              if (report.author.isNotEmpty) report.author,
              if (report.model.isNotEmpty) 'модель: ${report.model}',
            ].join(' · '),
            style: body(12, color: C.muted),
          ),
          if (report.question.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Вопрос: ${report.question}', style: body(14)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ToolButton(
                label: 'Копировать',
                icon: Icons.copy,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: report.content));
                  if (context.mounted) showSoon(context, 'Текст отчёта скопирован');
                },
              ),
              ToolButton(
                label: 'PDF',
                icon: Icons.picture_as_pdf_outlined,
                onPressed: () => shareAiReportPdf(context, report),
              ),
            ],
          ),
          const Divider(height: 28, color: C.lineSoft),
          MarkdownText(report.content),
          const SizedBox(height: 12),
          Text(
            'Отчёт подготовлен ИИ на основе данных журнала. Перед решениями проверьте выводы.',
            style: body(12, color: C.muted),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------
// Простой показ Markdown (заголовки, списки, **жирный**) без доп. пакетов
// ------------------------------------------------------------

class MarkdownText extends StatelessWidget {
  final String text;

  const MarkdownText(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      final t = line.trimLeft();
      if (t.isEmpty) {
        children.add(const SizedBox(height: 6));
      } else if (t.startsWith('#')) {
        final h = t.replaceFirst(RegExp(r'^#+\s*'), '');
        children.add(Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(_plain(h), style: cond(t.startsWith('## ') || t.startsWith('# ') ? 19 : 17)),
        ));
      } else if (RegExp(r'^[-*•]\s+').hasMatch(t)) {
        final indent = (line.length - t.length) >= 2 ? 18.0 : 0.0;
        children.add(Padding(
          padding: EdgeInsets.only(left: indent, bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('•  ', style: body(15, color: C.orange)),
              Expanded(child: _rich(t.replaceFirst(RegExp(r'^[-*•]\s+'), ''))),
            ],
          ),
        ));
      } else if (t.startsWith('|')) {
        if (RegExp(r'^\|[\s\-:|]+\|?$').hasMatch(t)) continue; // строка-разделитель таблицы
        children.add(Text(
          t.split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join('  ·  '),
          style: body(14),
        ));
      } else if (t == '---' || t == '***') {
        children.add(const Divider(color: C.lineSoft));
      } else {
        children.add(Padding(padding: const EdgeInsets.only(bottom: 3), child: _rich(t)));
      }
    }
    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  /// Текст с **жирными** фрагментами
  static Widget _rich(String s) {
    final spans = <TextSpan>[];
    final parts = s.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      spans.add(TextSpan(text: parts[i].replaceAll('`', '')));
    }
    return Text.rich(TextSpan(style: body(15), children: spans));
  }
}

/// Markdown → обычный текст (для заголовков и PDF)
String _plain(String s) => s.replaceAll('**', '').replaceAll('`', '');

// ------------------------------------------------------------
// PDF
// ------------------------------------------------------------

Future<void> shareAiReportPdf(BuildContext context, AiReport r) async {
  try {
    final regular = await PdfGoogleFonts.robotoRegular();
    final bold = await PdfGoogleFonts.robotoBold();
    final orange = PdfColor.fromInt(C.orange.toARGB32());
    final grey = PdfColor.fromInt(C.muted.toARGB32());

    final doc = pw.Document(title: r.title, author: 'ТехЛайт');
    final widgets = <pw.Widget>[];
    for (final raw in r.content.split('\n')) {
      final t = raw.trim();
      if (t.isEmpty) {
        widgets.add(pw.SizedBox(height: 4));
      } else if (t.startsWith('#')) {
        widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8, bottom: 3),
          child: pw.Text(_plain(t.replaceFirst(RegExp(r'^#+\s*'), '')),
              style: pw.TextStyle(font: bold, fontSize: 13)),
        ));
      } else if (RegExp(r'^[-*•]\s+').hasMatch(t)) {
        widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('•  ', style: pw.TextStyle(font: bold, fontSize: 10, color: orange)),
            pw.Expanded(
              child: pw.Text(_plain(t.replaceFirst(RegExp(r'^[-*•]\s+'), '')),
                  style: pw.TextStyle(font: regular, fontSize: 10)),
            ),
          ]),
        ));
      } else if (RegExp(r'^\|[\s\-:|]+\|?$').hasMatch(t) || t == '---') {
        continue;
      } else {
        widgets.add(pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2),
          child: pw.Text(_plain(t), style: pw.TextStyle(font: regular, fontSize: 10)),
        ));
      }
    }

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (_) => pw.Row(children: [
        pw.Text('Тех', style: pw.TextStyle(font: bold, fontSize: 10)),
        pw.Text('Лайт', style: pw.TextStyle(font: bold, fontSize: 10, color: orange)),
        pw.Spacer(),
        pw.Text(plantName, style: pw.TextStyle(font: regular, fontSize: 9, color: grey)),
      ]),
      footer: (ctx) => pw.Row(children: [
        pw.Text('Отчёт подготовлен ИИ на основе данных журнала ТО',
            style: pw.TextStyle(font: regular, fontSize: 8, color: grey)),
        pw.Spacer(),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: pw.TextStyle(font: regular, fontSize: 8, color: grey)),
      ]),
      build: (_) => [
        pw.SizedBox(height: 10),
        pw.Text('ИИ-отчёт по обслуживанию оборудования', style: pw.TextStyle(font: bold, fontSize: 16)),
        pw.SizedBox(height: 3),
        pw.Text(
          'Период: ${r.periodLabel}${r.workshop.isEmpty ? '' : ' · цех: ${r.workshop}'} · сформирован ${fmtDate(r.createdAt)}',
          style: pw.TextStyle(font: regular, fontSize: 9, color: grey),
        ),
        if (r.question.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text('Вопрос: ${r.question}', style: pw.TextStyle(font: bold, fontSize: 10)),
          ),
        pw.Divider(color: grey, thickness: 0.5),
        ...widgets,
      ],
    ));

    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'II_otchet_${sqlDate(r.from)}_${sqlDate(r.to)}.pdf',
    );
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось создать PDF: $e');
  }
}

// ============================================================
// ЧАТ С ИИ: вопрос в свободной форме, ответ по данным журнала за 90 дней.
// Переписка хранится в памяти, пока открыто приложение.
// ============================================================

class AiChatMessage {
  final bool fromUser;
  final String text;
  final bool isError;

  const AiChatMessage(this.fromUser, this.text, {this.isError = false});

  Map<String, String> toJson() => {'role': fromUser ? 'user' : 'assistant', 'content': text};
}

/// История чата (живёт, пока открыто приложение)
final aiChat = <AiChatMessage>[];

/// Отправляет переписку на сервер и возвращает ответ ИИ
Future<String> askAi(List<AiChatMessage> history) async {
  try {
    final res = await db.functions.invoke('ai-report', body: {
      'mode': 'chat',
      'messages': [for (final m in history.where((m) => !m.isError)) m.toJson()],
    });
    final data = res.data;
    if (data is Map && data['error'] != null) throw Exception(data['error']);
    return ((data as Map)['content'] ?? '').toString();
  } on FunctionException catch (e) {
    final d = e.details;
    if (d is Map && d['error'] != null) throw Exception(d['error']);
    throw Exception('Ошибка сервера (${e.status}). Проверьте, что функция ai-report создана.');
  }
}

const aiChatSuggestions = [
  'Какой станок чаще всего ломается?',
  'Где просрочено ТО?',
  'Сколько потратили на запчасти за месяц?',
  'Что проверить в первую очередь?',
];

class AiChatScreen extends StatefulWidget {
  final String? initialQuestion;

  const AiChatScreen({super.key, this.initialQuestion});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuestion?.trim() ?? '';
    if (q.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _send(q));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    setState(() {
      aiChat.add(AiChatMessage(true, text));
      _busy = true;
    });
    _toBottom();
    try {
      final answer = await askAi(aiChat);
      aiChat.add(AiChatMessage(false, answer.isEmpty ? 'Пустой ответ, попробуйте переформулировать.' : answer));
    } catch (e) {
      aiChat.add(AiChatMessage(false, errorText(e), isError: true));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _toBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = isNarrow(context) ? 12.0 : 36.0;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 16, pad, 8),
              child: DetailTopBar(
                caption: 'Чат с ИИ',
                trailing: aiChat.isEmpty
                    ? null
                    : ToolButton(
                        label: 'Новый чат',
                        icon: Icons.refresh,
                        onPressed: _busy ? () {} : () => setState(aiChat.clear),
                      ),
              ),
            ),
            Expanded(
              child: aiChat.isEmpty && !_busy
                  ? ListView(
                      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 24),
                      children: [
                        Icon(Icons.auto_awesome, color: C.orange, size: 40),
                        const SizedBox(height: 10),
                        Text('Спросите ИИ о вашем оборудовании',
                            textAlign: TextAlign.center, style: cond(22)),
                        const SizedBox(height: 6),
                        Text(
                          'ИИ видит журнал ТО за последние 90 дней: поломки, простои, затраты, сроки ТО.',
                          textAlign: TextAlign.center,
                          style: body(14, color: C.muted),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in aiChatSuggestions)
                              SelectChip(label: s, selected: false, onTap: () => _send(s)),
                          ],
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 8),
                      itemCount: aiChat.length + (_busy ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i == aiChat.length) return const _TypingBubble();
                        return _ChatBubble(message: aiChat[i]);
                      },
                    ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: 'Ваш вопрос…', counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SquareIconButton(
                    icon: Icons.send,
                    tooltip: 'Отправить',
                    filled: true,
                    onPressed: () => _send(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final AiChatMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final user = message.fromUser;
    final maxW = MediaQuery.sizeOf(context).width * (isNarrow(context) ? 0.85 : 0.7);
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxW),
        decoration: BoxDecoration(
          color: user ? C.ink : Colors.white,
          borderRadius: BorderRadius.zero,
          border: user ? null : Border.all(color: message.isError ? C.red : C.line),
        ),
        child: user
            ? SelectableText(message.text, style: body(15, color: Colors.white))
            : message.isError
                ? SelectableText(message.text, style: body(14, color: C.red))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarkdownText(message.text),
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          icon: const Icon(Icons.copy, size: 16, color: C.muted),
                          tooltip: 'Копировать',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: message.text));
                            if (context.mounted) showSoon(context, 'Ответ скопирован');
                          },
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.zero,
          border: Border.all(color: C.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: C.orange),
            ),
            const SizedBox(width: 10),
            Text('ИИ думает…', style: body(14, color: C.muted)),
          ],
        ),
      ),
    );
  }
}

/// Поле «Спросить ИИ» на вкладке «ИИ-отчёты»: вопрос открывает чат
class AiAskBox extends StatefulWidget {
  const AiAskBox({super.key});

  @override
  State<AiAskBox> createState() => _AiAskBoxState();
}

class _AiAskBoxState extends State<AiAskBox> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _open([String? q]) {
    final text = (q ?? _c.text).trim();
    _c.clear();
    FocusScope.of(context).unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AiChatScreen(initialQuestion: text.isEmpty ? null : text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isPcUi) {
      // на ПК — одной строкой: вопрос и «Спросить»
      return WhiteBox(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.auto_awesome, color: C.orange),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _c,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _open(),
                decoration: const InputDecoration(hintText: 'Спросить ИИ: какой станок чаще всего ломается?', isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(height: 38, child: OrangeButton(label: 'Спросить', icon: Icons.send, onPressed: () => _open())),
            if (aiChat.isNotEmpty) ...[
              const SizedBox(width: 8),
              ToolButton(label: 'Открыть чат', icon: Icons.chat_outlined, onPressed: () => _open()),
            ],
          ],
        ),
      );
    }

    return WhiteBox(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.chat_outlined, color: C.orange),
              const SizedBox(width: 10),
              Expanded(child: Text('Спросить ИИ', style: cond(17))),
              if (aiChat.isNotEmpty)
                TextButton(onPressed: () => _open(), child: Text('Открыть чат', style: body(14, color: C.orange))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _open(),
                  decoration: const InputDecoration(hintText: 'Например: какой станок чаще всего ломается?'),
                ),
              ),
              const SizedBox(width: 8),
              SquareIconButton(icon: Icons.send, tooltip: 'Спросить', filled: true, onPressed: () => _open()),
            ],
          ),
        ],
      ),
    );
  }
}
