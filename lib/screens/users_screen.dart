part of '../main.dart';

// ============================================================
// ПОЛЬЗОВАТЕЛИ: администратор создаёт, меняет и удаляет профили.
// Работает через серверную функцию manage-users в Supabase,
// потому что создавать аккаунты можно только с секретным ключом,
// а он хранится на сервере, не в приложении.
// ============================================================

class AppUser {
  final String id;
  final String email;
  final String fullName;
  final String role;

  const AppUser({required this.id, required this.email, required this.fullName, required this.role});

  bool get isAdmin => role == 'admin';
  String get roleLabel => isAdmin ? 'Администратор' : 'Мастер';
}

/// Вызов серверной функции. Возвращает ответ или бросает ошибку с понятным текстом.
Future<dynamic> manageUsers(Map<String, dynamic> body) async {
  try {
    final res = await db.functions.invoke('manage-users', body: body);
    final data = res.data;
    if (data is Map && data['error'] != null) throw Exception(data['error']);
    return data;
  } on FunctionException catch (e) {
    final d = e.details;
    if (d is Map && d['error'] != null) throw Exception(d['error']);
    throw Exception('Ошибка сервера (${e.status}). Проверьте, что функция manage-users создана.');
  }
}

String errorText(Object e) => e.toString().replaceFirst('Exception: ', '');

class UsersScreen extends StatefulWidget {
  /// true — вкладка в оболочке ПК: без кнопки «назад»
  final bool embedded;

  const UsersScreen({super.key, this.embedded = false});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<AppUser> _users = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await manageUsers({'action': 'list'});
      final list = (data['users'] as List).cast<Map>();
      _users = [
        for (final u in list)
          AppUser(
            id: u['id'],
            email: u['email'] ?? '',
            fullName: u['full_name'] ?? '',
            role: u['role'] ?? 'master',
          ),
      ]..sort((a, b) => a.fullName.compareTo(b.fullName));
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openForm([AppUser? user]) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _UserFormDialog(user: user),
    );
    if (changed == true) {
      _load();
      // если админ поменял своё ФИО — обновим шапку
      if (user?.id == auth.profile?.id) auth.loadProfile();
    }
  }

  Future<void> _delete(AppUser u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить пользователя?'),
        content: Text('${u.fullName} (${u.email}) больше не сможет войти в приложение. Записи в журнале останутся.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Удалить', style: TextStyle(color: C.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await manageUsers({'action': 'delete', 'id': u.id});
      _load();
    } catch (e) {
      if (mounted) showSoon(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: C.orange,
          child: ListView(
            padding: widget.embedded ? pagePadding(context) : const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              if (!widget.embedded) ...[
                const DetailTopBar(caption: 'Настройки · пользователи'),
                const SizedBox(height: 14),
              ],
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                child: Row(
                  children: [
                    Expanded(child: Text('Пользователи', style: cond(30))),
                    if (!_loading) Text('${_users.length} чел.', style: cond(15, color: C.muted)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Мастера вносят записи в журнал. Администраторы ещё добавляют оборудование, шаблоны и пользователей.',
                style: body(14, color: C.muted),
              ),
              const SizedBox(height: 16),
              OrangeButton(label: 'Добавить пользователя', icon: Icons.person_add_alt_1, onPressed: () => _openForm()),
              const SizedBox(height: 16),
              if (_loading)
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator(color: C.orange)),
                )
              else if (_error != null)
                WhiteBox(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Не удалось загрузить список', style: cond(18, color: C.red)),
                      const SizedBox(height: 6),
                      Text(_error!, style: body(13, color: C.muted)),
                      const SizedBox(height: 10),
                      TextButton(onPressed: _load, child: Text('Повторить', style: cond(15, color: C.orange))),
                    ],
                  ),
                )
              else
                WhiteBox(
                  child: Column(
                    children: [
                      for (final u in _users)
                        _UserRow(
                          user: u,
                          isMe: u.id == auth.profile?.id,
                          onEdit: () => _openForm(u),
                          onDelete: () => _delete(u),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 28),
              const GuestPinCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  final AppUser user;
  final bool isMe;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _UserRow({required this.user, required this.isMe, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onEdit,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              color: user.isAdmin ? C.orange : C.ink,
              child: Text(
                user.fullName.isEmpty ? '?' : user.fullName.characters.first.toUpperCase(),
                style: cond(18, color: Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.fullName.isEmpty ? 'Без имени' : user.fullName + (isMe ? '  (вы)' : ''),
                    style: cond(17),
                  ),
                  Text(user.email, style: body(13, color: C.muted)),
                ],
              ),
            ),
            OutlineTag(text: user.roleLabel, color: user.isAdmin ? C.orange : C.muted),
            IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Изменить', onPressed: onEdit),
            if (!isMe)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: C.red),
                tooltip: 'Удалить',
                onPressed: onDelete,
              ),
          ],
        ),
      ),
    );
  }
}

/// Окно создания / редактирования пользователя
class _UserFormDialog extends StatefulWidget {
  final AppUser? user;

  const _UserFormDialog({this.user});

  @override
  State<_UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<_UserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.fullName ?? '');
  late final _email = TextEditingController(text: widget.user?.email ?? '');
  final _password = TextEditingController();
  late String _role = widget.user?.role ?? 'master';
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.user == null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isNew) {
        await manageUsers({
          'action': 'create',
          'email': _email.text.trim(),
          'password': _password.text,
          'full_name': _name.text.trim(),
          'role': _role,
        });
      } else {
        await manageUsers({
          'action': 'update',
          'id': widget.user!.id,
          'full_name': _name.text.trim(),
          'role': _role,
          if (_password.text.isNotEmpty) 'password': _password.text,
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _error = errorText(e);
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMe = widget.user?.id == auth.profile?.id;
    return AlertDialog(
      title: Text(_isNew ? 'Новый пользователь' : 'Изменить пользователя', style: cond(22)),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'ФИО', hintText: 'Иванов И.П.'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Введите ФИО' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                enabled: _isNew,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Почта (логин)'),
                validator: (v) => (v == null || !v.contains('@') || !v.contains('.')) ? 'Введите почту' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                decoration: InputDecoration(
                  labelText: _isNew ? 'Пароль' : 'Новый пароль (если нужно сменить)',
                ),
                validator: (v) {
                  if (!_isNew && (v == null || v.isEmpty)) return null;
                  return (v == null || v.length < 6) ? 'Минимум 6 символов' : null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Роль'),
                items: const [
                  DropdownMenuItem(value: 'master', child: Text('Мастер')),
                  DropdownMenuItem(value: 'admin', child: Text('Администратор')),
                ],
                // свою роль менять нельзя, чтобы случайно не потерять доступ
                onChanged: isMe ? null : (v) => setState(() => _role = v ?? 'master'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: body(13, color: C.red)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Отмена'),
        ),
        _saving
            ? Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.orange)),
              )
            : TextButton(
                onPressed: _save,
                child: Text(_isNew ? 'Создать' : 'Сохранить', style: cond(16, color: C.orange)),
              ),
      ],
    );
  }
}

/// Гостевой доступ: PIN-код, который главный механик сообщает подрядчикам.
/// Гость сканирует QR камерой телефона, открывает страницу станка
/// и с этим PIN может вносить записи. Пустой PIN — только просмотр.
class GuestPinCard extends StatefulWidget {
  const GuestPinCard({super.key});

  @override
  State<GuestPinCard> createState() => _GuestPinCardState();
}

class _GuestPinCardState extends State<GuestPinCard> {
  final _pin = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _hide = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await db.from('settings').select('value').eq('key', 'guest_pin').maybeSingle();
      _pin.text = (row?['value'] ?? '') as String;
    } catch (e) {
      _error = 'Не удалось загрузить: выполните supabase/guest_access.sql';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save({bool disable = false}) async {
    final pin = disable ? '' : _pin.text.trim();
    if (!disable && !RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      setState(() => _error = 'PIN — от 4 до 8 цифр');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await db.from('settings').upsert({'key': 'guest_pin', 'value': pin});
      if (disable) _pin.clear();
      if (mounted) showSoon(context, disable ? 'Гостевые записи отключены' : 'PIN-код сохранён');
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return WhiteBox(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.qr_code_scanner, color: C.orange),
              const SizedBox(width: 8),
              Text('Гостевой доступ по QR', style: cond(20)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Приезжий мастер сканирует QR камерой телефона — без приложения и входа. '
            'Он видит только паспорт этого станка. Вносить записи он может, только введя PIN-код. '
            'Если PIN пустой — гостям доступен только просмотр.',
            style: body(13, color: C.muted),
          ),
          const SizedBox(height: 12),
          if (_loading)
            Center(child: CircularProgressIndicator(color: C.orange))
          else ...[
            TextField(
              controller: _pin,
              obscureText: _hide,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'PIN-код для гостей (4–8 цифр)',
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: body(13, color: C.red)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: _saving ? null : () => _save(disable: true),
                  child: Text('Отключить записи гостей', style: cond(15, color: C.muted)),
                ),
                const Spacer(),
                SizedBox(
                  height: 44,
                  child: OrangeButton(label: 'Сохранить PIN', onPressed: _saving ? () {} : () => _save()),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
