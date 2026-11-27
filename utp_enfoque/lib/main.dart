import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'account_gate.dart';
import 'account_lifecycle_service.dart';
import 'android_reminder_backend.dart';
import 'auth_page.dart';
import 'home_page.dart';
import 'password_recovery_service.dart';
import 'reminder_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_PE');
  final preferences = await SharedPreferences.getInstance();
  final reminders = ReminderService(preferences, AndroidReminderBackend());
  await reminders.initialize();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  SupabaseClient? cloud;
  String? startupError;
  if (url.isNotEmpty || key.isNotEmpty) {
    try {
      if (url.isEmpty || key.isEmpty) {
        throw StateError('Configuración incompleta');
      }
      await Supabase.initialize(url: url, publishableKey: key);
      cloud = Supabase.instance.client;
    } catch (_) {
      startupError =
          'Revisa SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY y vuelve a iniciar la aplicación.';
    }
  }
  runApp(
    EnfoqueApp(
      preferences: preferences,
      cloud: cloud,
      startupError: startupError,
      reminders: reminders,
    ),
  );
}

class EnfoqueApp extends StatefulWidget {
  const EnfoqueApp({
    required this.preferences,
    this.cloud,
    this.startupError,
    this.reminders,
    this.recoveryClientFactory = createPasswordRecoveryClient,
    this.lifecycleService,
    this.manageAccountLifecycle = true,
    this.enableCoachmarks = true,
    super.key,
  });
  final SharedPreferences preferences;
  final SupabaseClient? cloud;
  final String? startupError;
  final ReminderService? reminders;
  final SupabaseClient Function() recoveryClientFactory;
  final AccountLifecycleService? lifecycleService;
  final bool manageAccountLifecycle, enableCoachmarks;

  @override
  State<EnfoqueApp> createState() => _EnfoqueAppState();
}

class _EnfoqueAppState extends State<EnfoqueApp> {
  late final settings = AppSettings(widget.preferences);
  final _navigator = GlobalKey<NavigatorState>();
  final _registration = ValueNotifier(false);
  StreamSubscription<AuthState>? _authChanges;

  @override
  void initState() {
    super.initState();
    var userId = widget.cloud?.auth.currentUser?.id;
    widget.reminders?.setOwner(widget.cloud == null ? 'local' : userId);
    _authChanges = widget.cloud?.auth.onAuthStateChange.listen((event) {
      final nextId = event.session?.user.id;
      if (nextId == userId) return;
      userId = nextId;
      widget.reminders?.setOwner(nextId);
      if (!_registration.value) {
        _navigator.currentState?.popUntil((route) => route.isFirst);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _authChanges?.cancel();
    _registration.dispose();
    settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      title: 'UTP Enfoque',
      theme: settings.theme,
      locale: const Locale('es', 'PE'),
      supportedLocales: const [Locale('es', 'PE')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final systemScale = media.textScaler.scale(1);
        return MediaQuery(
          data: media.copyWith(
            textScaler: settings.largeText
                ? TextScaler.linear(systemScale < 2 ? 2 : systemScale)
                : media.textScaler,
            disableAnimations: settings.reduceMotion || media.disableAnimations,
          ),
          child: child!,
        );
      },
      home: widget.startupError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(widget.startupError!),
                ),
              ),
            )
          : _SessionGate(
              preferences: widget.preferences,
              settings: settings,
              cloud: widget.cloud,
              reminders: widget.reminders,
              recoveryClientFactory: widget.recoveryClientFactory,
              lifecycleService: widget.lifecycleService,
              manageAccountLifecycle: widget.manageAccountLifecycle,
              enableCoachmarks: widget.enableCoachmarks,
              registration: _registration,
              onRegistrationChanged: (value) {
                if (mounted) {
                  _registration.value = value;
                }
              },
            ),
    ),
  );
}

class _SessionGate extends StatelessWidget {
  const _SessionGate({
    required this.preferences,
    required this.settings,
    this.cloud,
    this.reminders,
    required this.registration,
    required this.onRegistrationChanged,
    required this.recoveryClientFactory,
    this.lifecycleService,
    required this.manageAccountLifecycle,
    required this.enableCoachmarks,
  });
  final SharedPreferences preferences;
  final AppSettings settings;
  final SupabaseClient? cloud;
  final ReminderService? reminders;
  final ValueNotifier<bool> registration;
  final ValueChanged<bool> onRegistrationChanged;
  final SupabaseClient Function() recoveryClientFactory;
  final AccountLifecycleService? lifecycleService;
  final bool manageAccountLifecycle, enableCoachmarks;

  Widget home(
    User? user, {
    ValueChanged<AccountState>? onAccountChanged,
    bool accountManagementAvailable = true,
  }) => HomePage(
    key: ValueKey(user?.id ?? 'local'),
    preferences: preferences,
    cloud: cloud,
    settings: settings,
    user: user,
    reminders: reminders,
    lifecycleService: lifecycleService,
    onAccountChanged: onAccountChanged,
    accountManagementAvailable: accountManagementAvailable,
    enableCoachmarks: enableCoachmarks,
  );

  @override
  Widget build(BuildContext context) {
    final client = cloud;
    if (client == null) return home(null);
    return ValueListenableBuilder<bool>(
      valueListenable: registration,
      builder: (context, registering, _) => StreamBuilder<AuthState>(
        stream: client.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final user = client.auth.currentUser;
          return user == null || registering
              ? AuthPage(
                  client: client,
                  onRegistrationChanged: onRegistrationChanged,
                  recoveryClientFactory: recoveryClientFactory,
                )
              : manageAccountLifecycle
              ? AccountGate(
                  key: ValueKey('account-${user.id}'),
                  client: client,
                  service: lifecycleService ?? AccountLifecycleService(),
                  reminders: reminders,
                  builder: (changed, available) => home(
                    user,
                    onAccountChanged: changed,
                    accountManagementAvailable: available,
                  ),
                )
              : home(user);
        },
      ),
    );
  }
}
