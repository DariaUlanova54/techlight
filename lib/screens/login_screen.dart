part of '../main.dart';

// ============================================================
// СТАРТ: если уже вошли — грузим данные, иначе экран входа
// ============================================================

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  late final Future<bool> _future = _start();

  Future<bool> _start() async {
    if (!auth.isLoggedIn) return false;
    await auth.loadProfile();
    await store.loadAll();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SplashScreen();
        }
        if (snap.hasError) {
          return LoginScreen(initialError: 'Не удалось загрузить данные: ${snap.error}');
        }
        return snap.data == true ? const HomeScreen() : const LoginScreen();
      },
    );
  }
}

// ============================================================
// ЭКРАН ВХОДА
// ============================================================

class LoginScreen extends StatefulWidget {
  final String? initialError;

  const LoginScreen({super.key, this.initialError});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _hidePassword = true;
  late String? _error = widget.initialError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await auth.signIn(_email.text, _password.text);
      await store.loadAll();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    } on AuthException catch (e) {
      setState(() => _error = e.message.contains('Invalid login')
          ? 'Неверная почта или пароль'
          : 'Ошибка входа: ${e.message}');
    } catch (e) {
      setState(() => _error = 'Нет связи с сервером: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: SafeArea(child: _form()));
  }

  Widget _form() {
    return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppLogo(),
                    const SizedBox(height: 8),
                    Text('Учёт обслуживания и ремонта оборудования', style: body(14, color: C.muted)),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.only(top: 12),
                      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.ink, width: 2))),
                      child: Text('Вход', style: cond(26)),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Почта'),
                      validator: (v) => (v == null || !v.contains('@')) ? 'Введите почту' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _hidePassword,
                      decoration: InputDecoration(
                        labelText: 'Пароль',
                        suffixIcon: IconButton(
                          icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'Введите пароль' : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: body(13, color: C.red)),
                    ],
                    const SizedBox(height: 20),
                    _loading
                        ? Center(child: CircularProgressIndicator(color: C.orange))
                        : OrangeButton(label: 'Войти', onPressed: _submit),
                    SizedBox(height: 28),
                    // слоган под формой
                    Text.rich(
                      TextSpan(
                        style: cond(16, color: C.muted),
                        children: [
                          TextSpan(text: 'Сканируй'),
                          TextSpan(text: ' · ', style: TextStyle(color: C.orange)),
                          TextSpan(text: 'Записывай'),
                          TextSpan(text: ' · ', style: TextStyle(color: C.orange)),
                          TextSpan(text: 'Анализируй'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }
}

// ============================================================
// ЛОГОТИП И ЗАСТАВКА
// ============================================================

/// Логотип «ТехЛайт» (onDark — для тёмного фона)
class AppLogo extends StatelessWidget {
  final double size;
  final bool onDark;

  const AppLogo({super.key, this.size = 34, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : C.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.settings, color: ink, size: size * 0.6),
        SizedBox(width: size * 0.2),
        Text.rich(TextSpan(children: [
          TextSpan(text: 'Тех', style: cond(size, color: ink)),
          TextSpan(text: 'Лайт', style: cond(size, color: onDark ? C.orangeLight : C.orange)),
        ])),
      ],
    );
  }
}

/// Заставка, пока загружаются профиль и данные
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 40),
            const SizedBox(height: 8),
            Text('Учёт обслуживания и ремонта оборудования', style: body(14, color: C.muted)),
            const SizedBox(height: 28),
            SizedBox(
              width: 180,
              child: LinearProgressIndicator(minHeight: 3, color: C.orange, backgroundColor: C.lineSoft),
            ),
            const SizedBox(height: 10),
            Text('ЗАГРУЖАЕМ ДАННЫЕ…', style: caps(size: 12)),
          ],
        ),
      ),
    );
  }
}
