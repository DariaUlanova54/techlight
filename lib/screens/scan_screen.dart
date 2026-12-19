part of '../main.dart';

// ============================================================
// СКАНЕР QR: на телефоне — камера, на ПК — ввод номера вручную
// ============================================================

/// Камера есть только на телефоне (Android / iPhone)
bool get hasCamera =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

class ScanScreen extends StatefulWidget {
  /// true — экран выбирает позицию склада и возвращает её, а не открывает карточку
  final bool pickPart;

  /// true — экран выбирает станок для обхода и возвращает его
  final bool pickEquipment;

  const ScanScreen({super.key, this.pickPart = false, this.pickEquipment = false});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _code = TextEditingController();
  MobileScannerController? _camera;
  bool _busy = false; // чтобы один QR не открыл паспорт несколько раз
  bool _torch = false;

  @override
  void initState() {
    super.initState();
    if (hasCamera) {
      _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _camera?.dispose();
    super.dispose();
  }

  /// Понимает, что отсканировано, и открывает нужный экран. false — ничего не найдено.
  /// Сначала QR станка или инв. номер, затем QR позиции или артикул.
  bool _open(String code) {
    if (widget.pickEquipment) {
      final found = store.findByCode(code);
      if (found == null) return false;
      Navigator.pop(context, found);
      return true;
    }
    if (widget.pickPart) {
      final p = store.findPartByCode(code);
      if (p == null) return false;
      Navigator.pop(context, p);
      return true;
    }
    final e = extractPartId(code) == null ? store.findByCode(code) : null;
    if (e != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => PassportScreen(equipmentId: e.id)),
      );
      return true;
    }
    final p = store.findPartByCode(code);
    if (p == null) return false;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PartScreen(partId: p.id)));
    return true;
  }

  /// Открывает по коду, введённому вручную
  void _openByCode(String code) {
    if (_open(code)) return;
    showSoon(context, widget.pickPart ? 'Позиция «$code» не найдена' : '«$code» не найдено');
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy) return;
    final value = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
    if (value == null || value.trim().isEmpty) return;
    _busy = true;
    if (_open(value)) return;
    showSoon(context, widget.pickPart ? 'Это не QR-код позиции склада' : 'Этот QR-код не относится к ТехЛайт');
    // даём навести камеру на другой код
    Future.delayed(const Duration(seconds: 2), () => _busy = false);
  }

  Future<void> _toggleTorch() async {
    if (_camera == null) {
      showSoon(context, 'Фонарик есть только на телефоне');
      return;
    }
    await _camera!.toggleTorch();
    setState(() => _torch = !_torch);
  }

  @override
  Widget build(BuildContext context) {
    const light = Color(0xFFB8BEC6);
    final darkBorder = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: const BorderSide(color: Colors.white30),
    );

    return Scaffold(
      backgroundColor: C.camera,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailTopBar(
                caption: 'Сканер QR-кода',
                icon: Icons.close,
                dark: true,
                trailing: SquareIconButton(
                  icon: _torch ? Icons.flashlight_off_outlined : Icons.flashlight_on_outlined,
                  tooltip: 'Фонарик',
                  dark: true,
                  onPressed: _toggleTorch,
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 260,
                          height: 260,
                          child: Stack(
                            children: [
                              if (_camera != null)
                                Positioned.fill(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.zero,
                                    child: MobileScanner(
                                      controller: _camera,
                                      onDetect: _onDetect,
                                      errorBuilder: (context, error) => Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Text(
                                            'Нет доступа к камере.\nРазрешите его в настройках телефона.',
                                            textAlign: TextAlign.center,
                                            style: body(14, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              const Positioned.fill(child: ScanFrame()),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text('Наведите камеру на QR-код', style: cond(24, color: Colors.white)),
                        const SizedBox(height: 6),
                        Text(
                          widget.pickPart
                              ? (hasCamera ? 'Наклейка находится на полке склада' : 'На компьютере камеры нет — введите артикул ниже')
                              : hasCamera
                                  ? 'На корпусе оборудования или на полке склада'
                                  : 'На компьютере камеры нет — введите номер ниже, например ИН-001',
                          textAlign: TextAlign.center,
                          style: body(14, color: light),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Text(widget.pickPart ? 'ИЛИ ВВЕДИТЕ АРТИКУЛ' : 'ИЛИ ВВЕДИТЕ ИНВ. НОМЕР ИЛИ АРТИКУЛ', style: caps(color: light)),
              const SizedBox(height: 6),
              TextField(
                controller: _code,
                style: body(16, color: Colors.white),
                onSubmitted: (_) => _openByCode(_code.text),
                decoration: InputDecoration(
                  hintText: widget.pickPart ? 'Артикул' : 'ИН-001',
                  hintStyle: const TextStyle(color: Colors.white54),
                  fillColor: Colors.white10,
                  border: darkBorder,
                  enabledBorder: darkBorder,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 54,
                child: OrangeButton(label: widget.pickPart ? 'Выбрать' : 'Открыть', onPressed: () => _openByCode(_code.text)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScanFrame extends StatelessWidget {
  const ScanFrame({super.key});

  @override
  Widget build(BuildContext context) {
    const side = BorderSide(color: C.orangeLight, width: 4);
    Widget corner(Border border) => Container(width: 44, height: 44, decoration: BoxDecoration(border: border));

    return SizedBox(
      width: 260,
      height: 260,
      child: Stack(
        children: [
          Positioned(left: 0, top: 0, child: corner(const Border(left: side, top: side))),
          Positioned(right: 0, top: 0, child: corner(const Border(right: side, top: side))),
          Positioned(left: 0, bottom: 0, child: corner(const Border(left: side, bottom: side))),
          Positioned(right: 0, bottom: 0, child: corner(const Border(right: side, bottom: side))),
          Positioned(left: 20, right: 20, top: 129, child: Container(height: 2, color: C.orangeLight)),
        ],
      ),
    );
  }
}

