part of '../main.dart';

// ============================================================
// ОБНОВЛЕНИЯ ПРИЛОЖЕНИЯ (телефон и ПК)
// В таблице app_versions лежит номер последней версии и ссылка на файл:
//   platform = 'android' — APK, platform = 'windows' — ZIP с программой для ПК.
// При запуске, при возврате в приложение и раз в 15 минут приложение
// сравнивает её со своей и предлагает обновиться.
//   Android: скачивается APK, пользователь нажимает «Установить».
//   Windows: приложение само скачивает ZIP, закрывается, заменяет файлы и запускается снова.
// ============================================================

bool get isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get isWindowsApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// Платформа для таблицы app_versions (null — обновления не поддерживаются)
String? get updatePlatform {
  if (isAndroidApp) return 'android';
  // на ПК обновляем только собранную программу, а не запуск из VS Code (flutter run)
  if (isWindowsApp && kReleaseMode) return 'windows';
  return null;
}

class AppUpdate {
  final int code;
  final String name;
  final String url;
  final String notes;

  const AppUpdate({required this.code, required this.name, required this.url, required this.notes});
}

/// Номер сборки, переданный при сборке через publish.ps1 (--dart-define=APP_BUILD=…)
const _buildFromPublish = int.fromEnvironment('APP_BUILD');

/// Номер текущей сборки — число после «+» в version в pubspec.yaml
Future<int> currentBuildNumber() async {
  if (_buildFromPublish > 0) return _buildFromPublish;
  final info = await PackageInfo.fromPlatform();
  // при сборке --split-per-abi Android добавляет к номеру 1000 × код процессора (2003 вместо 3)
  return (int.tryParse(info.buildNumber) ?? 0) % 1000;
}

/// Есть ли версия новее установленной? null — обновлений нет
Future<AppUpdate?> fetchUpdate(String platform) async {
  final current = await currentBuildNumber();
  final row = await db
      .from('app_versions')
      .select()
      .eq('platform', platform)
      .order('version_code', ascending: false)
      .limit(1)
      .maybeSingle();
  if (row == null) return null;
  final code = ((row['version_code'] ?? 0) as num).toInt();
  if (code <= current) return null;
  return AppUpdate(
    code: code,
    name: row['version_name'] ?? '$code',
    url: row['apk_url'] ?? '',
    notes: row['notes'] ?? '',
  );
}

/// Номер версии, которую уже предложили (чтобы не показывать окно повторно)
int _offeredUpdateCode = 0;
bool _updateCheckRunning = false;

/// Проверка обновлений. manual = true — пользователь сам нажал «Проверить обновления»
Future<void> checkForUpdate(BuildContext context, {bool manual = false}) async {
  final platform = updatePlatform;
  if (platform == null) {
    if (manual) {
      showSoon(
        context,
        isWindowsApp
            ? 'Приложение запущено из VS Code — обновления работают в собранной программе'
            : 'Обновления через приложение есть на телефоне и ПК',
      );
    }
    return;
  }
  if (_updateCheckRunning) return;
  _updateCheckRunning = true;
  try {
    final u = await fetchUpdate(platform);
    if (!context.mounted) return;
    if (u == null) {
      if (manual) showSoon(context, 'У вас последняя версия');
      return;
    }
    // автоматически предлагаем каждую версию один раз; вручную — всегда
    if (!manual && u.code <= _offeredUpdateCode) return;
    _offeredUpdateCode = u.code;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Доступна новая версия ${u.name}', style: cond(22)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (u.notes.isNotEmpty) ...[
              Text('Что нового:', style: body(14)),
              const SizedBox(height: 4),
              Text(u.notes, style: body(14)),
              const SizedBox(height: 12),
            ],
            Text(
              platform == 'windows'
                  ? 'Нажмите «Обновить» — программа скачает новую версию, перезапустится '
                      'и откроется уже обновлённой. Данные и вход сохранятся.'
                  : 'Нажмите «Обновить» — файл скачается. Откройте его и нажмите «Установить». '
                      'Данные и вход сохранятся.',
              style: body(13, color: C.muted),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Позже')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (platform == 'windows') {
                await installWindowsUpdate(context, u);
              } else {
                final ok = await ul.launchUrl(Uri.parse(u.url), mode: ul.LaunchMode.externalApplication);
                if (!ok && context.mounted) showSoon(context, 'Не удалось открыть ссылку на обновление');
              }
            },
            child: Text('Обновить', style: cond(16, color: C.orange)),
          ),
        ],
      ),
    );
  } catch (e) {
    if (manual && context.mounted) showSoon(context, 'Не удалось проверить обновления: $e');
  } finally {
    _updateCheckRunning = false;
  }
}

// ------------------------------------------------------------
// Обновление на Windows
// 1) скачиваем ZIP во временную папку (с полосой прогресса);
// 2) запускаем маленький скрипт PowerShell и закрываем приложение;
// 3) скрипт ждёт закрытия, распаковывает файлы поверх старых и запускает программу.
// ------------------------------------------------------------

Future<void> installWindowsUpdate(BuildContext context, AppUpdate u) async {
  final progress = ValueNotifier<double?>(null);
  final status = ValueNotifier<String>('Скачиваю обновление…');
  var dialogOpen = true;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Обновление до ${u.name}', style: cond(22)),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<String>(
                valueListenable: status,
                builder: (_, s, _) => Text(s, style: body(14)),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<double?>(
                valueListenable: progress,
                builder: (_, p, _) => LinearProgressIndicator(value: p, color: C.orange, minHeight: 6),
              ),
            ],
          ),
        ),
      ),
    ),
  ).then((_) => dialogOpen = false);

  void closeDialog() {
    if (dialogOpen && context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  try {
    final tempDir = await io.Directory.systemTemp.createTemp('techlight_update_');
    final zipFile = io.File('${tempDir.path}\\update.zip');

    // скачивание
    final client = io.HttpClient();
    final req = await client.getUrl(Uri.parse(u.url));
    final res = await req.close();
    if (res.statusCode != 200) throw Exception('сервер ответил ${res.statusCode}');
    final total = res.contentLength;
    var received = 0;
    final sink = zipFile.openWrite();
    await for (final chunk in res) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) {
        progress.value = received / total;
        status.value = 'Скачиваю обновление… ${(received / 1048576).toStringAsFixed(1)} из '
            '${(total / 1048576).toStringAsFixed(1)} МБ';
      }
    }
    await sink.close();
    client.close();

    // скрипт установки
    status.value = 'Устанавливаю, программа перезапустится…';
    progress.value = null;
    final exe = io.Platform.resolvedExecutable;
    final appDir = io.File(exe).parent.path;
    final script = io.File('${tempDir.path}\\install.ps1');
    await script.writeAsString('\uFEFF$_installScript', encoding: utf8); // BOM — чтобы PowerShell прочитал UTF-8

    // Запускаем установщик через службу Windows (WMI): так он не закроется вместе с программой.
    String q(String v) => '"$v"';
    final commandLine = [
      'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
      '-File', q(script.path),
      '-AppPid', '${io.pid}',
      '-Zip', q(zipFile.path),
      '-AppDir', q(appDir),
      '-Exe', q(exe),
    ].join(' ');
    final launcher = io.File('${tempDir.path}\\launch.ps1');
    final launchOut = '${tempDir.path}\\launch.txt';
    await launcher.writeAsString('\uFEFF$_launchScript', encoding: utf8);
    await io.Process.run('powershell.exe', [
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
      '-File', launcher.path,
      '-CommandLine', commandLine,
      '-Out', launchOut,
    ]);
    final launched = await io.File(launchOut).exists() &&
        (await io.File(launchOut).readAsString()).trim().startsWith('0 ');
    if (!launched) {
      // запасной путь — обычный запуск
      await io.Process.start('cmd.exe', ['/c', 'start', '""', '/min', ...commandLine.split(' ')],
          mode: io.ProcessStartMode.detached);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    io.exit(0);
  } catch (e) {
    closeDialog();
    if (context.mounted) showSoon(context, 'Не удалось обновить: $e');
  }
}

/// Скрипт PowerShell: ждёт закрытия программы, распаковывает ZIP поверх и запускает её снова
const _installScript = r'''
param([int]$AppPid, [string]$Zip, [string]$AppDir, [string]$Exe)
$ErrorActionPreference = 'Stop'
$log = Join-Path (Split-Path $Zip) 'install.log'
"START $(Get-Date) pid=$AppPid dir=$AppDir" | Out-File $log
try {
    # ждём, пока старая версия закроется (не дольше 30 секунд)
    try { Wait-Process -Id $AppPid -Timeout 30 -ErrorAction SilentlyContinue } catch {}
    Start-Sleep -Milliseconds 800
    $unpacked = Join-Path (Split-Path $Zip) 'files'
    Expand-Archive -Path $Zip -DestinationPath $unpacked -Force
    # файлы могут быть ещё заняты — несколько попыток
    for ($i = 0; $i -lt 10; $i++) {
        try { Copy-Item -Path (Join-Path $unpacked '*') -Destination $AppDir -Recurse -Force; break }
        catch { Start-Sleep -Seconds 1; if ($i -eq 9) { throw } }
    }
    "OK $(Get-Date)" | Out-File $log -Append
} catch {
    "ERROR $(Get-Date): $_" | Out-File $log -Append
}
Start-Process -FilePath $Exe -WorkingDirectory $AppDir
''';

/// Скрипт-запускатель: создаёт процесс установщика через WMI (вне программы) и пишет результат в файл
const _launchScript = r'''
param([string]$CommandLine, [string]$Out)
try {
    $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $CommandLine }
    "$($r.ReturnValue) $($r.ProcessId)" | Out-File $Out -Encoding ascii
} catch {
    "ERR $_" | Out-File $Out -Encoding ascii
}
''';
