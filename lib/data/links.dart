part of '../main.dart';

// ============================================================
// ССЫЛКИ И QR: что зашито в QR-код и как открыть станок по ссылке
// ============================================================

/// Что пишется в QR-код станка.
/// Если гостевой сайт настроен — ссылка на него (её откроет любая камера),
/// иначе — просто id (его понимает только сканер в приложении).
String qrData(Equipment e) => guestSiteUrl.isEmpty ? e.id : '$guestSiteUrl?id=${e.id}';

/// Достаёт id станка из того, что отсканировали или ввели:
/// «https://…/?id=…», «techlight://e/…», просто id или инвентарный номер.
String extractEquipmentCode(String raw) {
  final v = raw.trim();
  final uri = Uri.tryParse(v);
  if (uri != null && uri.hasScheme) {
    final q = uri.queryParameters['id'];
    if (q != null && q.isNotEmpty) return q;
    if (uri.scheme == 'techlight' && uri.pathSegments.isNotEmpty) return uri.pathSegments.last;
  }
  return v;
}

/// Что пишется в QR-код позиции склада. Позиции внутренние: гостевому сайту они не нужны
String partQrData(Part p) => 'techlight://p/${p.id}';

/// id позиции склада из QR-кода (`techlight://p/<id>`); для других кодов — null
String? extractPartId(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'techlight' || uri.host != 'p' || uri.pathSegments.isEmpty) return null;
  return uri.pathSegments.first.toLowerCase();
}

StreamSubscription<Uri>? _linkSub;

/// Слушаем ссылки вида `techlight://e/<id>` — их открывает кнопка
/// «Открыть в приложении» на гостевом сайте.
void listenDeepLinks(BuildContext context) {
  if (!isAndroidApp) return;
  final appLinks = AppLinks();
  appLinks.getInitialLink().then((u) {
    if (u != null && context.mounted) _openLink(context, u);
  });
  _linkSub ??= appLinks.uriLinkStream.listen((u) {
    if (context.mounted) _openLink(context, u);
  });
}

void _openLink(BuildContext context, Uri u) {
  if (extractPartId(u.toString()) != null) {
    final p = store.findPartByCode(u.toString());
    if (p == null) {
      showSoon(context, 'Позиция склада по ссылке не найдена');
    } else {
      openPart(context, p);
    }
    return;
  }
  if (u.scheme != 'techlight' && !u.queryParameters.containsKey('id')) return;
  final e = store.findByCode(u.toString());
  if (e == null) {
    showSoon(context, 'Оборудование по ссылке не найдено');
    return;
  }
  openPassport(context, e);
}
