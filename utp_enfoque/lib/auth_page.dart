import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'password_recovery_page.dart';
import 'password_recovery_service.dart';
import 'registration_errors.dart';
import 'registration_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({
    required this.client,
    this.onRegistrationChanged,
    this.recoveryClientFactory = createPasswordRecoveryClient,
    super.key,
  });
  final SupabaseClient client;
  final ValueChanged<bool>? onRegistrationChanged;
  final SupabaseClient Function() recoveryClientFactory;
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      if (mounted) {
        if (error.code == 'email_not_confirmed') {
          _password.clear();
          await _register(verificationEmail: _email.text.trim());
          return;
        }
        setState(() {
          _message = signInAuthMessage(error);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Revisa tu conexión y vuelve a intentarlo.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _register({String? verificationEmail}) async {
    widget.onRegistrationChanged?.call(true);
    try {
      final result = await Navigator.push<Object?>(
        context,
        MaterialPageRoute(
          builder: (_) => RegistrationPage(
            client: widget.client,
            verificationEmail: verificationEmail,
          ),
        ),
      );
      if (mounted && result is String) setState(() => _email.text = result);
    } finally {
      widget.onRegistrationChanged?.call(false);
    }
  }

  Future<void> _recoverPassword() async {
    FocusScope.of(context).unfocus();
    _password.clear();
    setState(() {
      _busy = true;
      _message = null;
    });
    SupabaseClient? recovery;
    try {
      recovery = widget.recoveryClientFactory();
      final result = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => PasswordRecoveryPage(
            client: recovery!,
            initialEmail: _email.text.trim(),
          ),
        ),
      );
      if (mounted && result != null) _email.text = result;
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos abrir la recuperación. Inténtalo nuevamente.',
        );
      }
    } finally {
      if (recovery != null) {
        try {
          await clearRecoverySession(recovery);
        } finally {
          await recovery.dispose();
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandLogo()),
                  const SizedBox(height: 40),
                  Text(
                    'Iniciar sesión',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Correo institucional',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                    validator: (v) =>
                        v != null &&
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(v.trim())
                        ? null
                        : 'Escribe un correo válido.',
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _password,
                    obscureText: _hidden,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _hidden
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: () => setState(() {
                          _hidden = !_hidden;
                        }),
                        icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (v) => v != null && v.length >= 8
                        ? null
                        : 'Usa al menos 8 caracteres.',
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _recoverPassword,
                      child: const Text('¿Olvidaste tu contraseña?'),
                    ),
                  ),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(_message!),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Procesando…' : 'Iniciar sesión'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _register,
                    child: const Text('Crear una cuenta'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
