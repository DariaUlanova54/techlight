part of '../main.dart';

// ============================================================
// УВЕДОМЛЕНИЯ О ПОЛОМКЕ НА ТЕЛЕФОНЕ.
// Приходят через Supabase Realtime, пока приложение запущено или свёрнуто.
// Если приложение закрыто полностью, нужен настоящий пуш (Firebase Cloud Messaging).
// ============================================================

final _notifications = ln.FlutterLocalNotificationsPlugin();
bool _notificationsReady = false;
int _notificationId = 0;

Future<void> initBreakdownNotifications() async {
  if (!isAndroidApp || _notificationsReady) return;
  try {
    await _notifications.initialize(
      settings: const ln.InitializationSettings(android: ln.AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    await _notifications
        .resolvePlatformSpecificImplementation<ln.AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _notificationsReady = true;
  } catch (e) {
    debugPrint('Уведомления недоступны: $e');
  }
}

Future<void> showBreakdownNotification(String equipment, String description) async {
  if (!_notificationsReady) return;
  try {
    await _notifications.show(
      id: _notificationId++,
      title: 'Поломка: $equipment',
      body: description,
      notificationDetails: const ln.NotificationDetails(
        android: ln.AndroidNotificationDetails(
          'breakdowns',
          'Поломки',
          channelDescription: 'Уведомления о новых поломках оборудования',
          importance: ln.Importance.high,
          priority: ln.Priority.high,
        ),
      ),
    );
  } catch (e) {
    debugPrint('Не удалось показать уведомление: $e');
  }
}
