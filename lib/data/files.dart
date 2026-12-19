part of '../main.dart';

// ============================================================
// ФАЙЛЫ: фото к записям журнала и документы станков.
// Хранятся в Supabase Storage, бакет «files» (закрытый — открываются по временным ссылкам).
// ============================================================

const filesBucket = 'files';

/// Максимальный размер одного файла
const maxFileBytes = 20 * 1024 * 1024;

String mimeFor(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'doc' => 'application/msword',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'dwg' => 'application/acad',
    _ => 'application/octet-stream',
  };
}

/// Временные ссылки на файлы (живут час) — чтобы не запрашивать заново при каждой перерисовке
final _signedUrls = <String, (String, DateTime)>{};

Future<String> fileUrl(String path) async {
  final cached = _signedUrls[path];
  if (cached != null && cached.$2.isAfter(DateTime.now())) return cached.$1;
  final url = await db.storage.from(filesBucket).createSignedUrl(path, 3600);
  _signedUrls[path] = (url, DateTime.now().add(const Duration(minutes: 55)));
  return url;
}

/// Открыть файл во внешней программе (PDF, Word…) или в браузере
Future<void> openStoredFile(BuildContext context, String path) async {
  try {
    final url = await fileUrl(path);
    final ok = await ul.launchUrl(Uri.parse(url), mode: ul.LaunchMode.externalApplication);
    if (!ok && context.mounted) showSoon(context, 'Не удалось открыть файл');
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось открыть файл: $e');
  }
}

/// Выбор фото: на телефоне — камера или галерея, на ПК — файлы с диска.
/// Возвращает список (байты, расширение).
Future<List<(Uint8List, String)>> pickPhotos(BuildContext context) async {
  final picker = ImagePicker();
  ImageSource? source = ImageSource.gallery;
  if (isAndroidApp) {
    source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_camera_outlined, color: C.orange),
              title: Text('Сфотографировать', style: body(16)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: C.orange),
              title: Text('Выбрать из галереи', style: body(16)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return [];
  }
  try {
    final files = source == ImageSource.camera
        ? [?(await picker.pickImage(source: ImageSource.camera, maxWidth: 1920, imageQuality: 80))]
        : await picker.pickMultiImage(maxWidth: 1920, imageQuality: 80);
    final result = <(Uint8List, String)>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      if (bytes.length > maxFileBytes) continue;
      final name = f.name.toLowerCase();
      result.add((bytes, name.contains('.') ? name.split('.').last : 'jpg'));
    }
    return result;
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось выбрать фото: $e');
    return [];
  }
}

/// Выбор документа с диска (PDF, фото, Word, Excel). Возвращает (имя, байты) или null
Future<(String, Uint8List)?> pickDocument(BuildContext context) async {
  try {
    final f = await fp.FilePicker.pickFile(
      type: fp.FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx', 'xls', 'xlsx', 'dwg'],
    );
    if (f == null) return null;
    final Uint8List bytes = await f.readAsBytes();
    if (bytes.length > maxFileBytes) {
      if (context.mounted) showSoon(context, 'Файл больше 20 МБ');
      return null;
    }
    return (f.name, bytes);
  } catch (e) {
    if (context.mounted) showSoon(context, 'Не удалось выбрать файл: $e');
    return null;
  }
}

/// Миниатюра фото из хранилища; по нажатию — во весь экран
class StoredImage extends StatelessWidget {
  final String path;
  final double size;
  final List<String> gallery; // все фото записи — листаются в полноэкранном просмотре

  const StoredImage({super.key, required this.path, this.size = 96, this.gallery = const []});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: fileUrl(path),
      builder: (context, snap) {
        return InkWell(
          borderRadius: BorderRadius.zero,
          onTap: snap.hasData
              ? () => showPhotoViewer(context, gallery.isEmpty ? [path] : gallery, gallery.indexOf(path))
              : null,
          child: Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.zero,
              border: Border.all(color: C.line),
            ),
            child: snap.hasData
                ? Image.network(
                    snap.data!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: C.muted),
                  )
                : snap.hasError
                    ? const Icon(Icons.broken_image_outlined, color: C.muted)
                    : Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: C.orange),
                        ),
                      ),
          ),
        );
      },
    );
  }
}

/// Полноэкранный просмотр фото с увеличением и листанием
void showPhotoViewer(BuildContext context, List<String> paths, int start) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) {
      final controller = PageController(initialPage: start < 0 ? 0 : start);
      return Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            PageView(
              controller: controller,
              children: [
                for (final p in paths)
                  FutureBuilder<String>(
                    future: fileUrl(p),
                    builder: (_, snap) => snap.hasData
                        ? InteractiveViewer(
                            maxScale: 5,
                            child: Center(child: Image.network(snap.data!, fit: BoxFit.contain)),
                          )
                        : Center(child: CircularProgressIndicator(color: C.orangeLight)),
                  ),
              ],
            ),
            Positioned(
              top: 16,
              right: 16,
              child: SafeArea(
                child: SquareIconButton(
                  icon: Icons.close,
                  tooltip: 'Закрыть',
                  dark: true,
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
