import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'password_recovery_service.dart';
import 'registration_errors.dart';
import 'registration_widgets.dart';
import 'student_profile.dart';
import 'verification_code_field.dart';

enum _RecoveryStep { email, code, password, success }

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({
    required this.client,
    this.initialEmail = '',
    this.now = DateTime.now,
    super.key,
  });
  // The caller owns this dedicated client and disposes it when the route closes.
  final SupabaseClient client;
  final String initialEmail;
  final DateTime Function() now;

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  final _emailForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  _RecoveryStep _step = _RecoveryStep.email;
  bool _busy = false;
  bool _hidden = true;
  bool _confirmationHidden = true;
  String? _message;
  String? _notice;
  String? _destination;
  String? _verifiedId;
  DateTime? _lastSent;
  String? _lastSentTo;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
    for (final controller in [_email, _code, _password, _confirmation]) {
      controller.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in [_email, _code, _password, _confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  int get _cooldown => _lastSent == null
      ? 0
      : (60 - widget.now().difference(_lastSent!).inSeconds).clamp(0, 60);
  bool get _canSend =>
      validateEmail(_email.text) == null &&
      (_email.text.trim().toLowerCase() != _lastSentTo || _cooldown == 0);
  List<bool> get _requirements =>
      passwordRequirements(_password.text, _confirmation.text);

  void _startCooldown(String email) {
    _lastSent = widget.now();
    _lastSentTo = email;
    _resumeCooldownTimer();
  }

  void _resumeCooldownTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldown == 0) timer.cancel();
      if (mounted) setState(() {});
    });
  }

  Future<void> _send({bool resend = false}) async {
    if (_busy) return;
    if (resend
        ? _cooldown != 0
        : !_canSend || !_emailForm.currentState!.validate()) {
      return;
    }
    final email = resend ? _destination! : _email.text.trim().toLowerCase();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
      _notice = null;
    });
    try {
      await widget.client.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      _startCooldown(email);
      _code.clear();
      setState(() {
        _destination = email;
        _step = _RecoveryStep.code;
        if (resend) {
          _notice =
              'Solicitud de reenvío enviada. Si el correo está asociado a una cuenta, recibirás otro código. Usa el del último correo.';
        }
      });
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = recoveryEmailMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos enviar el código. Revisa tu conexión y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_busy || !RegExp(r'^\d{6}$').hasMatch(_code.text)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
      _notice = null;
    });
    try {
      final response = await widget.client.auth.verifyOTP(
        email: _destination!,
        token: _code.text,
        type: OtpType.recovery,
      );
      final user = response.session?.user;
      if (user == null || user.email?.toLowerCase() != _destination) {
        await clearRecoverySession(widget.client);
        if (mounted) {
          setState(
            () => _message =
                'No pudimos verificar esta cuenta. Solicita un nuevo código.',
          );
        }
        return;
      }
      if (!mounted) return;
      _timer?.cancel();
      _code.clear();
      setState(() {
        _verifiedId = user.id;
        _step = _RecoveryStep.password;
      });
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

  Future<void> _save() async {
    if (_busy ||
        !_passwordForm.currentState!.validate() ||
        !_requirements.every((v) => v)) {
      return;
    }
    final session = widget.client.auth.currentSession;
    if (_verifiedId == null ||
        session == null ||
        session.isExpired ||
        session.user.id != _verifiedId ||
        session.user.email?.toLowerCase() != _destination) {
      setState(() => _busy = true);
      try {
        await _restartVerification();
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      _password.clear();
      _confirmation.clear();
      await clearRecoverySession(widget.client);
      if (mounted) {
        setState(() {
          _step = _RecoveryStep.success;
          _verifiedId = null;
        });
      }
    } on AuthException catch (error) {
      if (error.statusCode == '401' ||
          error.code == 'session_not_found' ||
          error.code == 'reauthentication_needed' ||
          error.code == 'reauthentication_not_valid') {
        await _restartVerification();
      } else if (mounted) {
        setState(() => _message = recoveryPasswordMessage(error));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No pudimos actualizar tu contraseña. Revisa tu conexión y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restartVerification() async {
    await clearRecoverySession(widget.client);
    if (!mounted) return;
    _code.clear();
    _password.clear();
    _confirmation.clear();
    if (_cooldown > 0) _resumeCooldownTimer();
    setState(() {
      _verifiedId = null;
      _step = _RecoveryStep.code;
      _message =
          'Tu sesión de recuperación venció. Solicita un nuevo código para continuar.';
    });
  }

  void _back() {
    if (_busy) return;
    if (_step == _RecoveryStep.code) {
      _code.clear();
      setState(() {
        _step = _RecoveryStep.email;
        _message = null;
        _notice = null;
      });
    } else {
      Navigator.pop(context, _destination ?? _email.text.trim());
    }
  }

  Widget _header() {
    final title = switch (_step) {
      _RecoveryStep.email => 'Recuperar contraseña',
      _RecoveryStep.code => 'Verificación de código',
      _RecoveryStep.password => 'Nueva contraseña',
      _RecoveryStep.success => 'Recuperación',
    };
    final logo = switch (_step) {
      _RecoveryStep.password =>
        _requirements.every((v) => v) ? 'password_valid' : 'password',
      _RecoveryStep.success => 'success',
      _ => 'email',
    };
    final mark = Semantics(
      label: 'UTP Enfoque',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              'assets/icons/recovery_logo_$logo.svg',
              width: 36.4,
              height: 26.6,
            ),
            const SizedBox(width: 4.2),
            SizedBox(
              width: 78.4 * MediaQuery.textScalerOf(context).scale(1),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'UTP',
                    style: TextStyle(
                      fontFamily: 'Michroma',
                      fontSize: 6.3,
                      height: 1.44,
                      letterSpacing: 1.05,
                    ),
                  ),
                  Text(
                    'Enfoque',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final navigation = Row(
      children: [
        IconButton.outlined(
          onPressed: _busy ? null : _back,
          tooltip: 'Volver',
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            minimumSize: const Size(44, 44),
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const DesignIcon('recovery_back', size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 370 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              navigation,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: mark),
            ],
          );
        }
        return SizedBox(
          height: 52,
          child: Row(
            children: [
              Expanded(child: navigation),
              const SizedBox(width: 8),
              mark,
            ],
          ),
        );
      },
    );
  }

  Widget _intro(int step, String asset, String title, String subtitle) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RegistrationProgress(
            step,
            labels: const [
              'Correo institucional',
              'Verificación',
              'Nueva contraseña',
            ],
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: RegistrationBadge(asset, iconSize: 29),
          ),
          const SizedBox(height: 20),
          RegistrationIntro(
            title,
            subtitle,
            titleStyle: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.286,
            ),
          ),
          const SizedBox(height: 20),
        ],
      );

  Widget _emailContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _intro(
        1,
        'recovery_mail',
        'Recupera tu acceso',
        'Ingresa tu correo institucional para solicitar un código de recuperación.',
      ),
      Form(
        key: _emailForm,
        child: RegistrationField(
          label: 'Correo institucional *',
          hint: 'usuario@utp.edu.pe',
          controller: _email,
          validator: validateEmail,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          prefixIcon: const Center(
            widthFactor: 1,
            child: DesignIcon('recovery_mail_input', size: 19),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const RegistrationNote(
        'Si el correo está asociado a una cuenta, recibirás un código de recuperación.',
        asset: 'recovery_info',
      ),
      if (_cooldown > 0 && _email.text.trim().toLowerCase() == _lastSentTo)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            'Puedes solicitar otro código en $_cooldown segundos.',
            style: const TextStyle(fontSize: 12, color: secondary),
          ),
        ),
      RegistrationMessage(_message),
    ],
  );

  Widget _codeContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _intro(
        2,
        'recovery_mail',
        'Verifica tu correo',
        'Si tu correo está asociado a una cuenta, recibirás un código de seis dígitos. Ingrésalo aquí.',
      ),
      SurfaceCard(
        child: Row(
          children: [
            const DesignIcon('recovery_mail_small', size: 22),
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
                    _destination!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _back,
              child: const Text('Cambiar'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Código de verificación',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      VerificationCodeField(
        controller: _code,
        onSubmitted: (_) => _verify(),
        minimumHeight: 60,
      ),
      const SizedBox(height: 8),
      Text(
        '${_code.text.length} de 6 dígitos ingresados',
        style: const TextStyle(fontSize: 12, color: secondary),
      ),
      RegistrationMessage(_message),
      const SizedBox(height: 20),
      Row(
        children: [
          const DesignIcon('recovery_clock', size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _cooldown == 0
                  ? 'El código vence en 10 minutos.'
                  : 'El código vence en 10 minutos. Reenvío en $_cooldown s.',
              style: const TextStyle(fontSize: 12, color: secondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _busy || _cooldown > 0 ? null : () => _send(resend: true),
        child: const Text('Reenviar código'),
      ),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Semantics(
            liveRegion: true,
            child: RegistrationNote(_notice!, asset: 'recovery_info'),
          ),
        ),
      const SizedBox(height: 20),
      const RegistrationNote(
        'Revisa también la carpeta de correo no deseado o spam.',
        asset: 'recovery_info',
      ),
    ],
  );

  Widget _passwordField({bool confirmation = false}) => RegistrationField(
    label: confirmation ? 'Confirmar contraseña *' : 'Nueva contraseña *',
    hint: confirmation
        ? 'Repite tu contraseña'
        : 'Escribe una nueva contraseña',
    controller: confirmation ? _confirmation : _password,
    obscureText: confirmation ? _confirmationHidden : _hidden,
    autofillHints: const [AutofillHints.newPassword],
    prefixIcon: Center(
      widthFactor: 1,
      child: DesignIcon(
        _requirements.every((v) => v) ? 'recovery_lock_valid' : 'recovery_lock',
        size: _requirements.every((v) => v) ? 20 : 19,
      ),
    ),
    validator: (value) => confirmation
        ? value == _password.text
              ? null
              : 'Las contraseñas no coinciden.'
        : _requirements.take(3).every((v) => v)
        ? null
        : 'Usa al menos 8 caracteres, una mayúscula y un número.',
    suffixIcon: IconButton(
      tooltip: confirmation
          ? (_confirmationHidden
                ? 'Mostrar confirmación'
                : 'Ocultar confirmación')
          : (_hidden ? 'Mostrar contraseña' : 'Ocultar contraseña'),
      onPressed: () => setState(() {
        if (confirmation) {
          _confirmationHidden = !_confirmationHidden;
        } else {
          _hidden = !_hidden;
        }
      }),
      icon: (confirmation ? _confirmationHidden : _hidden)
          ? const DesignIcon('recovery_eye', size: 20)
          : const Icon(Icons.visibility_off_outlined, size: 20),
    ),
  );

  Widget _passwordContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _intro(
        3,
        'recovery_shield',
        'Crea una nueva contraseña',
        'Elige una contraseña segura para volver a acceder a UTP Enfoque.',
      ),
      Form(
        key: _passwordForm,
        child: Column(
          children: [
            _passwordField(),
            const SizedBox(height: 16),
            _passwordField(confirmation: true),
          ],
        ),
      ),
      const SizedBox(height: 20),
      SurfaceCard(
        color: _requirements.every((v) => v) ? registrationSuccessTint : null,
        borderColor: _requirements.every((v) => v) ? registrationSuccess : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_requirements.every((v) => v) ? 'Contraseña segura' : 'Requisitos de seguridad'} · ${_requirements.where((v) => v).length} de 4',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            for (var i = 0; i < 4; i++) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  DesignIcon(
                    _requirements[i]
                        ? 'recovery_check_small'
                        : 'recovery_requirement',
                    size: 15,
                  ),
                  const SizedBox(width: 8),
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
      RegistrationMessage(_message),
    ],
  );

  Widget _successContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 64),
      const Text(
        'RECUPERACIÓN COMPLETADA',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: registrationSuccess,
        ),
      ),
      const SizedBox(height: 24),
      const Center(
        child: RegistrationBadge(
          'recovery_success',
          success: true,
          dimension: 96,
          iconSize: 48,
        ),
      ),
      const SizedBox(height: 24),
      const RegistrationIntro(
        'Contraseña actualizada',
        'Ya puedes iniciar sesión con tu nueva contraseña.',
        center: true,
        titleStyle: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          height: 1.286,
        ),
      ),
      const SizedBox(height: 24),
      SurfaceCard(
        padding: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                DesignIcon('recovery_check', size: 19),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cuenta institucional verificada',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: registrationSuccess,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _destination!,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final enabled =
        !_busy &&
        switch (_step) {
          _RecoveryStep.email => _canSend,
          _RecoveryStep.code => RegExp(r'^\d{6}$').hasMatch(_code.text),
          _RecoveryStep.password => _requirements.every((v) => v),
          _RecoveryStep.success => true,
        };
    final label = _busy
        ? 'Procesando…'
        : switch (_step) {
            _RecoveryStep.email => 'Enviar código',
            _RecoveryStep.code => 'Verificar código',
            _RecoveryStep.password => 'Actualizar contraseña',
            _RecoveryStep.success => 'Volver a iniciar sesión',
          };
    return PopScope(
      canPop: !_busy && _step != _RecoveryStep.code,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _back();
      },
      child: RegistrationShell(
        header: _header(),
        action: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(
                disabledBackgroundColor: const Color(0xFFE5E7EB),
                disabledForegroundColor: const Color(0xFF64748B),
              ),
              onPressed: !enabled
                  ? null
                  : switch (_step) {
                      _RecoveryStep.email => _send,
                      _RecoveryStep.code => _verify,
                      _RecoveryStep.password => _save,
                      _RecoveryStep.success => _back,
                    },
              child: Text(label),
            ),
            if (_step == _RecoveryStep.password) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.pop(context, _destination),
                child: const Text('Cancelar y volver al acceso'),
              ),
            ],
          ],
        ),
        child: AbsorbPointer(
          absorbing: _busy,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: switch (_step) {
              _RecoveryStep.email => _emailContent(),
              _RecoveryStep.code => _codeContent(),
              _RecoveryStep.password => _passwordContent(),
              _RecoveryStep.success => _successContent(),
            },
          ),
        ),
      ),
    );
  }
}
