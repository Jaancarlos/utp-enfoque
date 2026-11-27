import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:utp_enfoque/app_theme.dart';
import 'package:utp_enfoque/home_page.dart';
import 'package:utp_enfoque/main.dart';
import 'package:utp_enfoque/password_recovery_page.dart';

import 'cloud_activity_store_test.dart' as fixtures;
import 'registration_flow_test.dart'
    show capture, captureKey, setupViewport, tapVisible;

class _RecoveryServer {
  final requests = <http.Request>[];
  String password = 'Previous2026';
  bool failEmail = false;
  bool failUpdate = false;
  bool wrongAccount = false;

  Map<String, dynamic> get session {
    final value = fixtures.sessionFor(fixtures.firstUser);
    (value['user'] as Map)['email_confirmed_at'] = '2026-11-20T00:00:00Z';
    if (wrongAccount) (value['user'] as Map)['email'] = 'other@example.test';
    return value;
  }

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map;
    http.Response response(Object value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      request: request,
      headers: {
        'content-type': 'application/json',
        'x-supabase-api-version': '2024-01-01',
      },
    );
    switch (request.url.path) {
      case '/auth/v1/recover':
        return failEmail
            ? response({
                'code': 'unexpected_failure',
                'msg': 'Error sending recovery email',
              }, 500)
            : response({});
      case '/auth/v1/verify':
        return body['token'] == '482193'
            ? response(session)
            : response({
                'code': 'otp_expired',
                'msg': 'Token has expired or is invalid',
              }, 403);
      case '/auth/v1/user':
        if (failUpdate) {
          return response({
            'code': 'unexpected_failure',
            'msg': 'Service unavailable',
          }, 500);
        }
        if (body['password'] == password) {
          return response({
            'code': 'same_password',
            'msg': 'New password should be different',
          }, 422);
        }
        password = body['password'] as String;
        return response(session['user']);
      case '/auth/v1/token':
        return body['password'] == password
            ? response(session)
            : response({
                'code': 'invalid_credentials',
                'msg': 'Invalid login credentials',
              }, 400);
      case '/rest/v1/activities':
        return response([]);
      default:
        return response({});
    }
  }

  int count(String path) =>
      requests.where((r) => r.url.path.endsWith(path)).length;
}

Future<SupabaseClient> _anonymous(
  WidgetTester tester,
  _RecoveryServer server,
) async {
  final client = (await tester.runAsync(
    () => fixtures.testClient(server.handle),
  ))!;
  await tester.runAsync(() => client.auth.signOut(scope: SignOutScope.local));
  return client;
}

Future<void> _press(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.widgetWithText(FilledButton, text));
  await tester.tap(find.widgetWithText(FilledButton, text));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
}

Future<void> _emailAndCode(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('Correo institucional *')),
  );
  await tester.enterText(
    find.byKey(const ValueKey('Correo institucional *')),
    'student@example.test',
  );
  await tester.pumpAndSettle();
  await _press(tester, 'Enviar código');
  final code = find.byKey(const ValueKey('verificationCode'));
  await tester.ensureVisible(code);
  await tester.enterText(code, '482193');
  await tester.pumpAndSettle();
  await _press(tester, 'Verificar código');
}

Future<void> _password(
  WidgetTester tester,
  String value, {
  String? confirmation,
}) async {
  final first = find.byKey(const ValueKey('Nueva contraseña *'));
  final second = find.byKey(const ValueKey('Confirmar contraseña *'));
  await tester.ensureVisible(first);
  await tester.enterText(first, value);
  await tester.ensureVisible(second);
  await tester.enterText(second, confirmation ?? value);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('es_PE');
    for (final entry in {
      'PlusJakartaSans': 'assets/fonts/PlusJakartaSans.ttf',
      'Michroma': 'assets/fonts/Michroma.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'recovery verifies the code, changes the password and returns to sign-in without signing into the app',
    (tester) async {
      setupViewport(tester);
      final server = _RecoveryServer();
      final normal = await _anonymous(tester, server);
      final recovery = await _anonymous(tester, server);
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            enableCoachmarks: false,
            manageAccountLifecycle: false,
            preferences: await SharedPreferences.getInstance(),
            cloud: normal,
            recoveryClientFactory: () => recovery,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('¿Olvidaste tu contraseña?'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enviar código'),
            )
            .onPressed,
        isNull,
      );
      await capture(tester, 'recuperacion-01-correo');
      await tester.enterText(
        find.byKey(const ValueKey('Correo institucional *')),
        ' Student@Example.Test ',
      );
      await tester.pumpAndSettle();
      await _press(tester, 'Enviar código');
      expect(
        jsonDecode(
          server.requests
              .firstWhere((r) => r.url.path.endsWith('/recover'))
              .body,
        )['email'],
        'student@example.test',
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Reenviar código'),
            )
            .onPressed,
        isNull,
      );
      await capture(tester, 'recuperacion-02-codigo');
      final code = find.byKey(const ValueKey('verificationCode'));
      await tester.ensureVisible(code);
      await tester.enterText(code, '12345');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Verificar código'),
            )
            .onPressed,
        isNull,
      );
      expect(server.count('/user'), 0);
      await tester.enterText(code, '123456');
      await tester.pumpAndSettle();
      await _press(tester, 'Verificar código');
      expect(
        find.textContaining('El código es incorrecto o ha vencido'),
        findsOneWidget,
      );
      expect(recovery.auth.currentSession, isNull);
      await tester.ensureVisible(code);
      await tester.enterText(code, '482193');
      await tester.pumpAndSettle();
      await _press(tester, 'Verificar código');
      final verify =
          jsonDecode(
                server.requests
                    .lastWhere((r) => r.url.path.endsWith('/verify'))
                    .body,
              )
              as Map;
      expect(verify['type'], 'recovery');
      expect(verify['email'], 'student@example.test');
      expect(normal.auth.currentSession, isNull);
      expect(find.byType(HomePage), findsNothing);
      expect(recovery.auth.currentSession, isNotNull);
      await capture(tester, 'recuperacion-03-contrasena');
      await _password(tester, 'NewEnfoque2026', confirmation: 'Different2026');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Actualizar contraseña'),
            )
            .onPressed,
        isNull,
      );
      expect(server.count('/user'), 0);
      await tapVisible(tester, find.byTooltip('Mostrar contraseña'));
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('Nueva contraseña *')),
                matching: find.byType(TextField),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tapVisible(tester, find.byTooltip('Ocultar contraseña'));
      await _password(tester, 'NewEnfoque2026');
      await capture(tester, 'recuperacion-04-contrasena-valida');
      await _press(tester, 'Actualizar contraseña');
      expect(server.password, 'NewEnfoque2026');
      expect(server.count('/user'), 1);
      final update = server.requests.singleWhere(
        (r) => r.url.path.endsWith('/user'),
      );
      expect(update.method, 'PUT');
      expect(update.headers['authorization'], startsWith('Bearer '));
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(normal.auth.currentSession, isNull);
      expect(recovery.auth.currentSession, isNull);
      expect(find.byType(HomePage), findsNothing);
      await capture(tester, 'recuperacion-05-confirmacion');
      await _press(tester, 'Volver a iniciar sesión');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PasswordRecoveryPage), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(0))
            .controller!
            .text,
        'student@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'Previous2026');
      await _press(tester, 'Iniciar sesión');
      expect(normal.auth.currentSession, isNull);
      expect(
        find.textContaining('El correo o la contraseña no coinciden'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'NewEnfoque2026',
      );
      await _press(tester, 'Iniciar sesión');
      expect(find.byType(HomePage), findsOneWidget);
      expect(normal.auth.currentUser?.id, fixtures.firstUser);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(normal.dispose);
    },
  );

  testWidgets(
    'email failure allows retry and resend respects cooldown without exposing account existence',
    (tester) async {
      setupViewport(tester);
      final server = _RecoveryServer()..failEmail = true;
      final recovery = await _anonymous(tester, server);
      final settings = AppSettings(await SharedPreferences.getInstance());
      var now = DateTime(2026, 11, 20, 12);
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: PasswordRecoveryPage(
            client: recovery,
            initialEmail: 'unknown@example.test',
            now: () => now,
          ),
        ),
      );
      await _press(tester, 'Enviar código');
      expect(
        find.textContaining('No pudimos enviar el código'),
        findsOneWidget,
      );
      expect(find.text('Verifica tu correo'), findsNothing);
      server.failEmail = false;
      await _press(tester, 'Enviar código');
      expect(
        find.textContaining('Si tu correo está asociado a una cuenta'),
        findsOneWidget,
      );
      final code = find.byKey(const ValueKey('verificationCode'));
      await tester.ensureVisible(code);
      await tester.enterText(code, '123456');
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Reenviar código'),
            )
            .onPressed,
        isNull,
      );
      now = now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(find.text('Reenviar código'));
      await tester.tap(find.text('Reenviar código'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(server.count('/recover'), 3);
      expect(server.count('/resend'), 0);
      expect(
        find.textContaining('Solicitud de reenvío enviada'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(code).controller!.text, isEmpty);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Reenviar código'),
            )
            .onPressed,
        isNull,
      );
      expect(recovery.auth.currentSession, isNull);
      expect(server.count('/user'), 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(recovery.dispose);
      settings.dispose();
    },
  );

  testWidgets(
    'the password screen preserves data for service and same-password errors',
    (tester) async {
      setupViewport(tester);
      final server = _RecoveryServer();
      final recovery = await _anonymous(tester, server);
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: PasswordRecoveryPage(client: recovery),
        ),
      );
      await _emailAndCode(tester);
      await _password(tester, 'Previous2026');
      await _press(tester, 'Actualizar contraseña');
      expect(
        find.textContaining('diferente a la que usabas antes'),
        findsOneWidget,
      );
      expect(find.text('Contraseña actualizada'), findsNothing);
      server.failUpdate = true;
      await _password(tester, 'NewEnfoque2026');
      await _press(tester, 'Actualizar contraseña');
      expect(
        find.textContaining('No pudimos actualizar tu contraseña'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('Nueva contraseña *')),
            )
            .controller!
            .text,
        'NewEnfoque2026',
      );
      expect(server.password, 'Previous2026');
      server.failUpdate = false;
      await _press(tester, 'Actualizar contraseña');
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(recovery.auth.currentSession, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(recovery.dispose);
      settings.dispose();
    },
  );

  testWidgets(
    'a missing recovery session returns to verification instead of updating a password',
    (tester) async {
      setupViewport(tester);
      final server = _RecoveryServer();
      final recovery = await _anonymous(tester, server);
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: PasswordRecoveryPage(client: recovery),
        ),
      );
      await _emailAndCode(tester);
      await tester.runAsync(
        () => recovery.auth.signOut(scope: SignOutScope.local),
      );
      await _password(tester, 'NewEnfoque2026');
      await _press(tester, 'Actualizar contraseña');
      expect(find.text('Verifica tu correo'), findsOneWidget);
      expect(
        find.textContaining('Tu sesión de recuperación venció'),
        findsOneWidget,
      );
      expect(server.count('/user'), 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(recovery.dispose);
      settings.dispose();
    },
  );

  testWidgets('verification rejects a session belonging to a different email', (
    tester,
  ) async {
    setupViewport(tester);
    final server = _RecoveryServer()..wrongAccount = true;
    final recovery = await _anonymous(tester, server);
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        theme: settings.theme,
        home: PasswordRecoveryPage(client: recovery),
      ),
    );
    await _emailAndCode(tester);
    expect(find.text('Verifica tu correo'), findsOneWidget);
    expect(
      find.textContaining('No pudimos verificar esta cuenta'),
      findsOneWidget,
    );
    expect(recovery.auth.currentSession, isNull);
    expect(server.count('/user'), 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(recovery.dispose);
    settings.dispose();
  });

  testWidgets(
    'recovery supports large text, keyboard and cancellation after verification',
    (tester) async {
      setupViewport(tester, size: const Size(360, 800));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final server = _RecoveryServer();
      final normal = await _anonymous(tester, server);
      final recovery = await _anonymous(tester, server);
      await tester.pumpWidget(
        EnfoqueApp(
          enableCoachmarks: false,
          manageAccountLifecycle: false,
          preferences: await SharedPreferences.getInstance(),
          cloud: normal,
          recoveryClientFactory: () => recovery,
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('¿Olvidaste tu contraseña?'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await _emailAndCode(tester);
      await _password(tester, 'NewEnfoque2026');
      expect(tester.takeException(), isNull);
      expect(normal.auth.currentSession, isNull);
      await tester.ensureVisible(find.text('Cancelar y volver al acceso'));
      await tester.tap(find.text('Cancelar y volver al acceso'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PasswordRecoveryPage), findsNothing);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Iniciar sesión'),
            )
            .onPressed,
        isNotNull,
      );
      expect(normal.auth.currentSession, isNull);
      expect(recovery.auth.currentSession, isNull);
      expect(server.password, 'Previous2026');
      expect(server.count('/user'), 0);
      expect(find.byType(HomePage), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(normal.dispose);
    },
  );
}
