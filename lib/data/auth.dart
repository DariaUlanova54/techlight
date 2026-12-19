part of '../main.dart';

// ============================================================
// ВХОД И РОЛИ: кто вошёл в систему (мастер или администратор)
// ============================================================

class UserProfile {
  final String id;
  final String fullName;
  final String role; // 'master' или 'admin'

  const UserProfile({required this.id, required this.fullName, required this.role});

  bool get isAdmin => role == 'admin';
}

class AuthService extends ChangeNotifier {
  UserProfile? profile;

  bool get isLoggedIn => db.auth.currentSession != null;
  bool get isAdmin => profile?.isAdmin ?? false;
  String get name => profile?.fullName ?? '';

  /// Вход по почте и паролю
  Future<void> signIn(String email, String password) async {
    await db.auth.signInWithPassword(email: email.trim(), password: password);
    await loadProfile();
  }

  /// Загружает ФИО и роль текущего пользователя из таблицы profiles
  Future<void> loadProfile() async {
    final user = db.auth.currentUser;
    if (user == null) {
      profile = null;
      notifyListeners();
      return;
    }
    final row = await db.from('profiles').select().eq('id', user.id).maybeSingle();
    profile = UserProfile(
      id: user.id,
      fullName: (row?['full_name'] as String?)?.isNotEmpty == true ? row!['full_name'] : (user.email ?? ''),
      role: row?['role'] ?? 'master',
    );
    notifyListeners();
  }

  Future<void> signOut() async {
    await db.auth.signOut();
    profile = null;
    notifyListeners();
  }
}

final auth = AuthService();

/// ФИО того, кто сейчас вошёл (подставляется в записи журнала)
String get currentMaster => auth.name;

/// Выход из аккаунта и возврат на экран входа
Future<void> logout(BuildContext context) async {
  await store.stopRealtime();
  await auth.signOut();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (_) => false,
  );
}