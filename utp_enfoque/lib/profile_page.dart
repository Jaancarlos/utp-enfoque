import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'accessibility_page.dart';
import 'account_lifecycle_service.dart';
import 'account_pages.dart';
import 'app_theme.dart';
import 'coachmark.dart';
import 'design_widgets.dart';
import 'password_recovery_service.dart';
import 'registration_page.dart';
import 'reminder_service.dart';
import 'student_profile.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({
    required this.profile,
    required this.settings,
    required this.preferences,
    required this.onRefresh,
    this.client,
    this.user,
    this.reminders,
    this.lifecycleService,
    this.onAccountChanged,
    this.onReplayGuides,
    this.accountManagementAvailable = true,
    super.key,
  });
  final Future<StudentProfile?>? profile;
  final AppSettings settings;
  final SharedPreferences preferences;
  final VoidCallback onRefresh;
  final SupabaseClient? client;
  final User? user;
  final ReminderService? reminders;
  final AccountLifecycleService? lifecycleService;
  final ValueChanged<AccountState>? onAccountChanged;
  final VoidCallback? onReplayGuides;
  final bool accountManagementAvailable;
  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.all(36),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: const DesignIcon('fig_7a601', size: 24),
              ),
              const SizedBox(height: 20),
              Text(
                '¿Cerrar sesión?',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Para volver a ingresar, tendrás que iniciar sesión nuevamente.',
                textAlign: TextAlign.center,
                style: TextStyle(color: secondary),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Cerrar sesión'),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await reminders?.setOwner(null);
      await clearRecoverySession(client!);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos cerrar la sesión. Inténtalo nuevamente.'),
          ),
        );
      }
    }
  }

  Widget _group(List<Widget> options) => SurfaceCard(
    padding: 0,
    child: Column(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Divider(height: 1, color: border),
            ),
          options[i],
        ],
      ],
    ),
  );
  Future<void> _edit(BuildContext context, StudentProfile? data) async {
    if (client == null) return;
    final saved = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => RegistrationPage(
          client: client!,
          profileOnly: true,
          existingProfile: data,
        ),
      ),
    );
    if (saved == true) onRefresh();
  }

  void _reminders(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => _ReminderPreferences(reminders: reminders),
    ),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<StudentProfile?>(
    future: profile,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final first =
          data?.firstName ??
          user?.userMetadata?['first_name']?.toString() ??
          '';
      final last =
          data?.lastName ?? user?.userMetadata?['last_name']?.toString() ?? '';
      final name = '$first $last'.trim();
      final initials = [first, last]
          .where((s) => s.trim().isNotEmpty)
          .map((s) => s.trim()[0])
          .join()
          .toUpperCase();
      final now = DateTime.now();
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        children: [
          SurfaceCard(
            padding: 16,
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        initials.isEmpty ? 'UTP' : initials,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: brand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? 'Mi perfil' : name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            data == null
                                ? (client == null
                                      ? 'Modo local · Este dispositivo'
                                      : 'Estudiante UTP')
                                : '${data.studentCode} · Estudiante UTP · ${data.career}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text(
                        'PERIODO ACADÉMICO ${now.year}-${now.month < 7 ? 1 : 2}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: secondary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: successTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Activo',
                          style: TextStyle(
                            color: success,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    semanticsLabel: 'Cargando perfil',
                  ),
                ],
                if (client != null &&
                    snapshot.connectionState == ConnectionState.done &&
                    data == null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onRefresh,
                    child: const Text('Reintentar perfil'),
                  ),
                ],
              ],
            ),
          ),
          sectionLabel('MI CUENTA'),
          _group([
            ProfileOption(
              asset: 'fig_f9520',
              title: 'Datos académicos',
              subtitle: 'Malla curricular, créditos y ciclo',
              onTap: () => _edit(context, data),
            ),
            ProfileOption(
              asset: 'fig_92af2',
              title: 'Cuenta institucional',
              subtitle: user?.email ?? 'Datos guardados en este dispositivo',
              onTap: client == null
                  ? () => _edit(context, data)
                  : () async {
                      final result = await Navigator.push<AccountState>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AccountPage(
                            client: client!,
                            service:
                                lifecycleService ?? AccountLifecycleService(),
                            name: name,
                            managementAvailable: accountManagementAvailable,
                          ),
                        ),
                      );
                      if (result != null) onAccountChanged?.call(result);
                    },
            ),
          ]),
          sectionLabel('PREFERENCIAS'),
          _group([
            ProfileOption(
              asset: 'fig_b0a04',
              title: 'Notificaciones',
              subtitle: 'Alertas de entregas y anuncios',
              onTap: () => _reminders(context),
            ),
            ProfileOption(
              asset: 'fig_22bf8',
              title: 'Recordatorios',
              subtitle: 'Avisos previos a clases y talleres',
              onTap: () => _reminders(context),
            ),
            ProfileOption(
              asset: 'fig_d18ca',
              title: 'Accesibilidad',
              subtitle: 'Tamaño de texto y contraste',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AccessibilityPage(settings: settings),
                ),
              ),
            ),
          ]),
          sectionLabel('PRODUCTIVIDAD'),
          _group([
            ProfileOption(
              asset: 'fig_22bf8',
              title: 'Modo Enfoque',
              subtitle: '25 min de estudio y 5 min de descanso',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FocusPage()),
              ),
            ),
          ]),
          sectionLabel('OTROS'),
          _group([
            ProfileOption(
              asset: 'fig_6ca2c',
              title: 'Ayuda y soporte',
              subtitle: 'Preguntas frecuentes y guía de uso',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DesignPage(
                    title: 'Ayuda y soporte',
                    onBack: () => Navigator.pop(context),
                    actions: [
                      FilledButton(
                        onPressed: () async {
                          await Coachmark.reset(
                            preferences,
                            user?.id ?? 'local',
                          );
                          if (context.mounted) {
                            Navigator.pop(context);
                            onReplayGuides?.call();
                          }
                        },
                        child: const Text('Volver a mostrar las guías'),
                      ),
                    ],
                    children: [
                      const Text(
                        'Organiza tus actividades',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Usa + para registrar una tarea, evaluación o lectura. Puedes dictar los datos y revisarlos antes de guardar.',
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Los recordatorios se reciben en este teléfono con los permisos de Android activados. Al completar o eliminar una actividad, su aviso se cancela.',
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Desde Cuenta institucional puedes desactivar tu acceso o programar la eliminación con 30 días para cancelarla.',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ]),
          if (client != null) ...[
            const SizedBox(height: 12),
            SurfaceCard(
              padding: 0,
              color: tint,
              borderColor: brand,
              child: ProfileOption(
                asset: 'fig_0565e',
                title: 'Cerrar sesión',
                subtitle: 'Salir de tu cuenta en este dispositivo',
                danger: true,
                onTap: () => _logout(context),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'UTP Enfoque · Perfil y configuración',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
        ],
      );
    },
  );
}

class _ReminderPreferences extends StatefulWidget {
  const _ReminderPreferences({this.reminders});
  final ReminderService? reminders;
  @override
  State<_ReminderPreferences> createState() => _ReminderPreferencesState();
}

class _ReminderPreferencesState extends State<_ReminderPreferences> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.reminders ?? Listenable.merge(const []),
    builder: (context, _) => DesignPage(
      title: 'Recordatorios',
      onBack: () => Navigator.pop(context),
      actions: [
        FilledButton(
          onPressed: _busy || widget.reminders?.supported != true
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await widget.reminders!.requestAccess();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(_busy ? 'Revisando…' : 'Activar y revisar permisos'),
        ),
      ],
      children: [
        titleBlock(
          context,
          'Avisos de tus entregas',
          'Los recordatorios se programan en este dispositivo antes de la fecha de entrega.',
        ),
        const SizedBox(height: 16),
        InfoTile(
          asset: 'fig_b0a04',
          title: widget.reminders?.access.notifications == true
              ? 'Notificaciones permitidas'
              : 'Notificaciones desactivadas',
          body:
              'Permite las notificaciones de UTP Enfoque en Ajustes de Android.',
        ),
        const SizedBox(height: 12),
        InfoTile(
          asset: 'fig_22bf8',
          title: widget.reminders?.access.exact == true
              ? 'Avisos puntuales activados'
              : 'Revisa los avisos puntuales',
          body: 'Android necesita permiso para avisar a la hora elegida.',
        ),
        if (widget.reminders?.warning != null) ...[
          const SizedBox(height: 12),
          Text(widget.reminders!.warning!),
        ],
      ],
    ),
  );
}

class FocusPage extends StatefulWidget {
  const FocusPage({super.key});
  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  Timer? _timer;
  DateTime? _ends;
  int _remaining = 25 * 60;
  bool _break = false;
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_timer != null) {
      _timer!.cancel();
      _timer = null;
      setState(() => _ends = null);
      return;
    }
    _ends = DateTime.now().add(Duration(seconds: _remaining));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _remaining = _ends!
            .difference(DateTime.now())
            .inSeconds
            .clamp(0, 25 * 60);
        if (_remaining == 0) {
          _timer?.cancel();
          _timer = null;
          _ends = null;
        }
      });
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => DesignPage(
    title: 'Modo Enfoque',
    onBack: () => Navigator.pop(context),
    actions: [
      FilledButton(
        onPressed: _toggle,
        child: Text(_timer == null ? 'Iniciar' : 'Pausar'),
      ),
      OutlinedButton(
        onPressed: () {
          _timer?.cancel();
          _timer = null;
          setState(() => _remaining = _break ? 5 * 60 : 25 * 60);
        },
        child: const Text('Reiniciar'),
      ),
    ],
    children: [
      titleBlock(
        context,
        _break ? 'Tiempo de descanso' : 'Tiempo de estudio',
        '25 minutos de estudio y 5 minutos de descanso.',
      ),
      const SizedBox(height: 32),
      Text(
        '${(_remaining ~/ 60).toString().padLeft(2, '0')}:${(_remaining % 60).toString().padLeft(2, '0')}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 12,
        children: [
          ChoiceChip(
            label: const Text('Estudio'),
            selected: !_break,
            onSelected: (_) {
              _timer?.cancel();
              _timer = null;
              setState(() {
                _break = false;
                _remaining = 25 * 60;
              });
            },
          ),
          ChoiceChip(
            label: const Text('Descanso'),
            selected: _break,
            onSelected: (_) {
              _timer?.cancel();
              _timer = null;
              setState(() {
                _break = true;
                _remaining = 5 * 60;
              });
            },
          ),
        ],
      ),
    ],
  );
}
