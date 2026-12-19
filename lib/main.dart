import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'package:app_links/app_links.dart';
import 'package:archive/archive.dart' as arc; // с префиксами: чтение .xlsx при импорте на склад
import 'package:file_picker/file_picker.dart' as fp; // с префиксом, чтобы имена не пересеклись с другими пакетами
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as ln;
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart' as ul; // с префиксом: в supabase есть свой LaunchMode
import 'package:xml/xml.dart' as xml;


part 'data/auth.dart';
part 'screens/login_screen.dart';
part 'screens/users_screen.dart';
part 'theme/app_theme.dart';
part 'models/models.dart';
part 'data/helpers.dart';
part 'data/store.dart';
part 'data/export.dart';
part 'data/qr_labels.dart';
part 'data/updates.dart';
part 'data/links.dart';
part 'data/files.dart';
part 'screens/analytics_screens.dart';
part 'widgets/header_actions.dart';
part 'screens/home_screen.dart';
part 'screens/equipment_list_screen.dart';
part 'screens/passport_screen.dart';
part 'screens/journal_page.dart';
part 'screens/reports_page.dart';
part 'screens/ai_report_screen.dart';
part 'screens/add_passport_screen.dart';
part 'screens/criteria_screen.dart';
part 'screens/add_record_screen.dart';
part 'screens/scan_screen.dart';
part 'screens/record_screen.dart';
part 'screens/warehouse_page.dart';
part 'screens/part_screen.dart';
part 'screens/part_form_screen.dart';
part 'screens/movement_screen.dart';
part 'screens/part_import_screen.dart';
part 'widgets/common_widgets.dart';
part 'widgets/pc_shell.dart';
part 'data/notifications.dart';
part 'screens/ppr_screen.dart';
part 'screens/checklist_screen.dart';
part 'screens/budget_screen.dart';
part 'screens/purchase_screen.dart';
part 'screens/equipment_import_screen.dart';

const supabaseUrl = 'https://ibxosqscqlsztstxhqnv.supabase.co';
/// Адрес гостевого сайта для QR-кодов (GitHub Pages). Пусто — в QR пишется только id.
const guestSiteUrl = 'https://denkor22.github.io/techlight/';

const supabaseKey = 'sb_publishable_YArztSMahzOBaRl_-BGB-A_-jgn1lhn';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const MaintenanceApp());
}

/// Название предприятия (таблица settings, меняет администратор в ⋮ → «О компании»)
String get plantName => store.plantName;


// ============================================================
// ПРИЛОЖЕНИЕ И ТЕМА
// ============================================================

class MaintenanceApp extends StatelessWidget {
  const MaintenanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: C.line),
    );
    // прямые углы у всего стандартного: кнопки, окна, меню, чипы, календарь
    const sharp = RoundedRectangleBorder();
    const sharpStyle = ButtonStyle(shape: WidgetStatePropertyAll(sharp));

    return MaterialApp(
      title: 'ТехЛайт',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: C.orange,
          primary: C.orange,
          surface: C.bg,
          // окна, меню и календарь — чисто белые, без розового оттенка Material 3
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: Colors.white,
          surfaceTint: Colors.transparent,
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: sharp,
        ),
        popupMenuTheme: const PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: sharp,
        ),
        bottomSheetTheme: const BottomSheetThemeData(shape: sharp),
        chipTheme: const ChipThemeData(shape: sharp),
        snackBarTheme: const SnackBarThemeData(shape: sharp),
        tooltipTheme: const TooltipThemeData(decoration: BoxDecoration(color: C.ink)),
        filledButtonTheme: const FilledButtonThemeData(style: sharpStyle),
        outlinedButtonTheme: const OutlinedButtonThemeData(style: sharpStyle),
        textButtonTheme: const TextButtonThemeData(style: sharpStyle),
        iconButtonTheme: const IconButtonThemeData(style: sharpStyle),
        datePickerTheme: const DatePickerThemeData(
          shape: sharp,
          dayShape: WidgetStatePropertyAll(sharp),
          yearShape: WidgetStatePropertyAll(sharp),
        ),
        scaffoldBackgroundColor: C.bg,
        fontFamily: appFont, // поля ввода, диалоги, подсказки — тоже IBM Plex Sans
        textTheme: appTextTheme(),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          labelStyle: const TextStyle(color: C.muted),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(borderSide: BorderSide(color: C.orange)),
        ),
      ),
      home: const StartScreen(),
    );
  }
}

