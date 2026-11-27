import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'registration_errors.dart';
import 'registration_widgets.dart';
import 'student_profile.dart';
import 'verification_code_field.dart';

String? get registrationRedirect =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? 'pe.edu.utp.enfoque://login-callback/'
    : null;

enum RegistrationStep { personal, security, verification, success }

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({
    required this.client,
    super.key,
    this.existingProfile,
    this.profileOnly = false,
    this.verificationEmail,
  });
  final SupabaseClient client;
  final StudentProfile? existingProfile;
  final bool profileOnly;
  final String? verificationEmail;
  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _personalForm = GlobalKey<FormState>();
  final _securityForm = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _studentCode = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _code = TextEditingController();
  RegistrationStep _step = RegistrationStep.personal;
  String? _campus;
  String? _career;
  bool _consent = false;
  bool _hidden = true;
  bool _confirmationHidden = true;
  bool _busy = false;
  String? _message;
  String? _pendingEmail;
  DateTime? _lastSent;
  Timer? _timer;
  StreamSubscription<AuthState>? _authChanges;

  @override
  void initState() {
    super.initState();
    if (widget.verificationEmail != null) {
      _pendingEmail = widget.verificationEmail!.trim().toLowerCase();
      _step = RegistrationStep.verification;
    }
    final profile = widget.existingProfile;
    if (profile != null) {
      _firstName.text = profile.firstName;
      _lastName.text = profile.lastName;
      _studentCode.text = profile.studentCode;
      _campus = profile.campus;
      _career = profile.career;
      _consent = true;
    }
    if (widget.profileOnly) {
      _email.text = widget.client.auth.currentUser?.email ?? '';
    }
    for (final controller in [
      _firstName,
      _lastName,
      _studentCode,
      _email,
      _password,
      _confirmation,
      _code,
    ]) {
      controller.addListener(_changed);
    }
    _authChanges = widget.client.auth.onAuthStateChange.listen(
      (event) {
        _checkVerification(event.session?.user);
      },
      onError: (_) {
        if (mounted && _step == RegistrationStep.verification) {
          setState(
            () => _message =
                'No pudimos abrir tu sesión. Ingresa el código del correo para verificar tu cuenta.',
          );
        }
      },
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _checkVerification(User? user) {
    if (!mounted ||
        _step != RegistrationStep.verification ||
        user == null ||
        user.emailConfirmedAt == null) {
      return;
    }
    if (user.email?.toLowerCase() != _pendingEmail?.toLowerCase()) {
      setState(
        () => _message =
            'La confirmación corresponde a otro correo. Verifica la cuenta de $_pendingEmail.',
      );
      return;
    }
    _timer?.cancel();
    _password.clear();
    _confirmation.clear();
    _code.clear();
    setState(() {
      _step = RegistrationStep.success;
      _message = null;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authChanges?.cancel();
    for (final controller in [
      _firstName,
      _lastName,
      _studentCode,
      _email,
      _password,
      _confirmation,
      _code,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _personalReady =>
      validateName(_firstName.text) == null &&
      validateName(_lastName.text) == null &&
      validateStudentCode(_studentCode.text) == null &&
      validateEmail(_email.text) == null &&
      _campus != null &&
      _career != null &&
      _consent;

  List<bool> get _requirements =>
      passwordRequirements(_password.text, _confirmation.text);

  StudentProfile get _profile => StudentProfile(
    firstName: _firstName.text.trim(),
    lastName: _lastName.text.trim(),
    studentCode: _studentCode.text.trim().toUpperCase(),
    campus: _campus!,
    career: _career!,
    termsAcceptedAt:
        widget.existingProfile?.termsAcceptedAt ?? DateTime.now().toUtc(),
  );

  void _back() {
    if (_busy) return;
    if (_step == RegistrationStep.security) {
      setState(() {
        _step = RegistrationStep.personal;
        _message = null;
      });
    } else {
      Navigator.pop(context, _pendingEmail);
    }
  }

  Future<void> _continue() async {
    if (!_personalForm.currentState!.validate() || !_personalReady) return;
    FocusScope.of(context).unfocus();
    if (!widget.profileOnly) {
      setState(() {
        _step = RegistrationStep.security;
        _message = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _profile.save(widget.client);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos guardar tu perfil. Revisa tu conexión y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createAccount() async {
    if (!_securityForm.currentState!.validate() ||
        !_requirements.every((v) => v)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final email = _email.text.trim().toLowerCase();
      final result = await widget.client.auth.signUp(
        email: email,
        password: _password.text,
        emailRedirectTo: registrationRedirect,
        data: {..._profile.toJson(), 'profile_version': 1},
      );
      if (!mounted) return;
      setState(() {
        _pendingEmail = email;
        _step = RegistrationStep.verification;
        _code.clear();
      });
      _startResendTimer();
      _password.clear();
      _confirmation.clear();
      _checkVerification(result.session?.user);
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = registrationAuthMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos crear tu cuenta. Revisa tu conexión y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_busy || !RegExp(r'^\d{6}$').hasMatch(_code.text)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.client.auth.verifyOTP(
        email: _pendingEmail!,
        token: _code.text,
        type: OtpType.email,
      );
      _checkVerification(result.session?.user);
      if (mounted && _step == RegistrationStep.verification) {
        setState(
          () => _message =
              'No pudimos confirmar tu cuenta. Solicita un nuevo código.',
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = verificationAuthMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos verificar el código. Revisa tu conexión y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _resendSeconds {
    final sent = _lastSent;
    if (sent == null) return 0;
    return (60 - DateTime.now().difference(sent).inSeconds).clamp(0, 60);
  }

  void _startResendTimer() {
    _lastSent = DateTime.now();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _resendSeconds == 0) timer.cancel();
      if (mounted) setState(() {});
    });
  }

  Future<void> _resend() async {
    if (_resendSeconds != 0 || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.auth.resend(
        type: OtpType.signup,
        email: _pendingEmail!,
        emailRedirectTo: registrationRedirect,
      );
      if (!mounted) return;
      _startResendTimer();
      _code.clear();
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Solicitud de reenvío enviada'),
          content: const Text(
            'Si tu correo aún no está confirmado, recibirás un nuevo código. Usa el del último correo. Si ya lo confirmaste, vuelve a iniciar sesión.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = registrationAuthMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'No pudimos reenviar el correo. Revisa tu conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.auth.signOut(scope: SignOutScope.local);
      if (mounted) Navigator.pop(context, _pendingEmail);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = 'No pudimos volver al acceso. Inténtalo nuevamente.';
        });
      }
    }
  }

  Future<void> _select({required bool campus}) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 382),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  campus ? 'Elige tu sede' : 'Elige tu carrera',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                for (final value in campus ? campuses : careers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: ink,
                        alignment: Alignment.centerLeft,
                        minimumSize: const Size.fromHeight(48),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () => Navigator.pop(context, value),
                      child: Text(
                        value,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Volver'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        if (campus) {
          _campus = selected;
        } else {
          _career = selected;
        }
      });
    }
  }

  Future<void> _terms() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Colors.white,
      title: const Text('Términos y privacidad'),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Antes de crear tu cuenta, podrás consultar aquí las condiciones de uso y el tratamiento de tus datos personales.',
            ),
            SizedBox(height: 16),
            Text(
              'Contenido legal pendiente de validación por el equipo del proyecto.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Volver al registro'),
        ),
      ],
    ),
  );

  Widget _selector(String label, String hint, String? value, bool campus) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.43,
              color: secondary,
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: '$label, ${value ?? hint}',
            button: true,
            child: OutlinedButton(
              key: ValueKey(label),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              onPressed: () => _select(campus: campus),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value ?? hint,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: value == null ? const Color(0xFF64748B) : ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const DesignIcon('registration_chevron', size: 20),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _personal() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!widget.profileOnly) ...[
        const RegistrationProgress(1),
        const SizedBox(height: 16),
      ],
      RegistrationIntro(
        widget.profileOnly ? 'Completa tu perfil' : 'Crea tu cuenta',
        'Tu vida académica, en un solo lugar.\nCompleta tus datos para comenzar.',
      ),
      const SizedBox(height: 16),
      Form(
        key: _personalForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final names = [
                  RegistrationField(
                    label: 'Nombres *',
                    hint: 'Tus nombres',
                    controller: _firstName,
                    validator: validateName,
                    keyboardType: TextInputType.name,
                    autofillHints: const [AutofillHints.givenName],
                  ),
                  RegistrationField(
                    label: 'Apellidos *',
                    hint: 'Tus apellidos',
                    controller: _lastName,
                    validator: validateName,
                    keyboardType: TextInputType.name,
                    autofillHints: const [AutofillHints.familyName],
                  ),
                ];
                if (constraints.maxWidth < 330 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                  return Column(
                    children: [names[0], const SizedBox(height: 10), names[1]],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: names[0]),
                    const SizedBox(width: 12),
                    Expanded(child: names[1]),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            RegistrationField(
              label: 'Código de estudiante *',
              hint: 'Ej. U20210842',
              controller: _studentCode,
              validator: validateStudentCode,
            ),
            const SizedBox(height: 10),
            RegistrationField(
              label: 'Correo institucional *',
              hint: 'usuario@utp.edu.pe',
              controller: _email,
              validator: validateEmail,
              keyboardType: TextInputType.emailAddress,
              readOnly: widget.profileOnly,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: 10),
            _selector('Sede UTP *', 'Selecciona tu sede', _campus, true),
            const SizedBox(height: 10),
            _selector(
              'Carrera profesional *',
              'Selecciona tu carrera',
              _career,
              false,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Transform.scale(
              scale: 4 / 3,
              child: Checkbox(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                key: const ValueKey('registrationConsent'),
                semanticLabel:
                    'Acepto los términos de uso y la política de privacidad',
                value: _consent,
                onChanged: (value) => setState(() => _consent = value ?? false),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.5),
                ),
                side: const BorderSide(color: Color(0xFF64748B), width: .75),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextButton(
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(vertical: 8),
                minimumSize: const Size(48, 48),
              ),
              onPressed: _terms,
              child: Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(
                      text: 'Acepto los ',
                      style: TextStyle(color: secondary),
                    ),
                    TextSpan(
                      text: 'términos de uso',
                      style: TextStyle(color: brand),
                    ),
                    TextSpan(
                      text: ' y la ',
                      style: TextStyle(color: secondary),
                    ),
                    TextSpan(
                      text: 'política de privacidad',
                      style: TextStyle(color: brand),
                    ),
                    TextSpan(
                      text: ' de UTP Enfoque.',
                      style: TextStyle(color: secondary),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
      RegistrationMessage(_message),
      const SizedBox(height: 16),
    ],
  );

  Widget _security() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const RegistrationProgress(2),
      const SizedBox(height: 20),
      const RegistrationBadge('registration_shield'),
      const SizedBox(height: 20),
      const RegistrationIntro(
        'Protege tu cuenta',
        'Crea una contraseña segura para cuidar\ntu información académica.',
      ),
      const SizedBox(height: 20),
      Form(
        key: _securityForm,
        child: Column(
          children: [
            RegistrationField(
              label: 'Contraseña *',
              hint: 'Escribe una contraseña',
              controller: _password,
              obscureText: _hidden,
              autofillHints: const [AutofillHints.newPassword],
              validator: (value) => _requirements.take(3).every((v) => v)
                  ? null
                  : 'Usa 8 caracteres, una mayúscula y un número.',
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(height: 16),
            RegistrationField(
              label: 'Confirmar contraseña *',
              hint: 'Repite tu contraseña',
              controller: _confirmation,
              obscureText: _confirmationHidden,
              autofillHints: const [AutofillHints.newPassword],
              validator: (value) => value == _password.text
                  ? null
                  : 'Las contraseñas no coinciden. Vuelve a intentarlo.',
              suffixIcon: IconButton(
                tooltip: _confirmationHidden
                    ? 'Mostrar confirmación'
                    : 'Ocultar confirmación',
                onPressed: () =>
                    setState(() => _confirmationHidden = !_confirmationHidden),
                icon: Icon(
                  _confirmationHidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      SurfaceCard(
        color: _requirements.every((v) => v) ? registrationSuccessTint : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _requirements.every((v) => v)
                  ? 'Contraseña segura · 4 de 4'
                  : 'Tu contraseña debe tener:',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            for (var i = 0; i < 4; i++) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  DesignIcon(
                    _requirements[i]
                        ? 'registration_check'
                        : 'registration_requirement',
                    size: 16,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      [
                        'Al menos 8 caracteres',
                        'Una letra mayúscula',
                        'Un número',
                        'Ambas contraseñas deben coincidir',
                      ][i],
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: _requirements[i]
                            ? registrationSuccess
                            : secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      if (_confirmation.text.isNotEmpty && !_requirements.last)
        const RegistrationMessage(
          'Las contraseñas no coinciden. Vuelve a intentarlo.',
        ),
      RegistrationMessage(_message),
      const SizedBox(height: 16),
    ],
  );

  Widget _verification() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RegistrationProgress(3),
      const SizedBox(height: 20),
      const Align(
        alignment: Alignment.centerLeft,
        child: RegistrationBadge('registration_mail'),
      ),
      const SizedBox(height: 20),
      const RegistrationIntro(
        'Revisa tu correo',
        'Ingresa el código de 6 dígitos que enviamos a tu correo para verificar tu cuenta.',
      ),
      const SizedBox(height: 20),
      SurfaceCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const DesignIcon('registration_mail_small', size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CORREO INSTITUCIONAL',
                    style: TextStyle(
                      fontSize: 12,
                      color: secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _pendingEmail!,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : widget.verificationEmail != null
                  ? _back
                  : () => setState(() {
                      _step = RegistrationStep.personal;
                      _message = null;
                      _code.clear();
                    }),
              child: const Text('Cambiar'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Código de verificación',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: secondary,
        ),
      ),
      const SizedBox(height: 8),
      VerificationCodeField(
        controller: _code,
        onSubmitted: (_) => _verifyCode(),
      ),
      RegistrationMessage(_message),
      const SizedBox(height: 16),
      const RegistrationNote(
        'El código vence en 10 minutos. Puedes abrir tu correo en cualquier dispositivo e ingresarlo aquí.',
        asset: 'registration_clock',
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          const DesignIcon('registration_clock', size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _resendSeconds > 0
                  ? 'Puedes reenviar el código en ${(_resendSeconds ~/ 60).toString().padLeft(2, '0')}:${(_resendSeconds % 60).toString().padLeft(2, '0')}'
                  : '¿No llegó el correo? Puedes solicitar otro código.',
              style: const TextStyle(fontSize: 12, color: secondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _resendSeconds > 0 || _busy ? null : _resend,
        child: const Text('Reenviar código'),
      ),
      const SizedBox(height: 20),
      const RegistrationNote(
        '¿No llegó el correo? Revisa también la carpeta de correo no deseado o spam.',
      ),
      TextButton(
        onPressed: _busy ? null : _back,
        child: const Text('Volver a iniciar sesión'),
      ),
      const SizedBox(height: 16),
    ],
  );

  Widget _success() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 32),
      const RegistrationProgress(3, completed: true),
      const SizedBox(height: 24),
      const Center(
        child: RegistrationBadge('registration_success', success: true),
      ),
      const SizedBox(height: 24),
      RegistrationIntro(
        _firstName.text.trim().isEmpty
            ? '¡Tu cuenta está lista!'
            : '¡Todo listo, ${_firstName.text.trim()}!',
        'Tu cuenta ha sido creada y verificada.\nYa puedes organizar tu vida académica.',
        center: true,
      ),
      const SizedBox(height: 24),
      SurfaceCard(
        padding: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                DesignIcon('registration_check', size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Correo verificado',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: registrationSuccess,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(_pendingEmail!),
          ],
        ),
      ),
      const SizedBox(height: 24),
      const RegistrationNote(
        'Tu próximo paso: inicia sesión y agrega tu primera actividad.',
        asset: 'registration_calendar',
      ),
      RegistrationMessage(_message),
      const SizedBox(height: 16),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final personal = _step == RegistrationStep.personal;
    final security = _step == RegistrationStep.security;
    final success = _step == RegistrationStep.success;
    final enabled =
        !_busy &&
        (personal
            ? _personalReady
            : security
            ? _requirements.every((v) => v)
            : success || RegExp(r'^\d{6}$').hasMatch(_code.text));
    final label = _busy
        ? 'Procesando…'
        : personal
        ? widget.profileOnly
              ? 'Guardar perfil'
              : 'Continuar'
        : security
        ? 'Crear cuenta'
        : success
        ? 'Ir a iniciar sesión'
        : 'Verificar cuenta';
    return PopScope(
      canPop: !_busy && !security && !success,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy && security) _back();
      },
      child: RegistrationShell(
        key: ValueKey(_step),
        onBack: _busy || success ? null : _back,
        action: FilledButton(
          style: FilledButton.styleFrom(
            disabledBackgroundColor: const Color(0xFFE5E7EB),
            disabledForegroundColor: const Color(0xFF64748B),
          ),
          onPressed: enabled
              ? personal
                    ? _continue
                    : security
                    ? _createAccount
                    : success
                    ? _finish
                    : _verifyCode
              : null,
          child: Text(label),
        ),
        hint: security
            ? 'Luego verificaremos tu correo institucional.'
            : success
            ? 'Tu próximo gran avance empieza hoy.'
            : null,
        child: AbsorbPointer(
          absorbing: _busy,
          child: personal
              ? _personal()
              : security
              ? _security()
              : success
              ? _success()
              : _verification(),
        ),
      ),
    );
  }
}
