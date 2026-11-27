import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:utp_enfoque/app_theme.dart';
import 'package:utp_enfoque/auth_page.dart';
import 'package:utp_enfoque/home_page.dart';
import 'package:utp_enfoque/main.dart';
import 'package:utp_enfoque/registration_page.dart';
import 'package:utp_enfoque/student_profile.dart';

import 'cloud_activity_store_test.dart' as fixtures;

const captureKey = ValueKey('registrationCapture');

Future<void> capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  await tester.runAsync(() async {
    final rendered = await boundary.toImage(pixelRatio: 1);
    final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
    await Directory('evidence').create(recursive: true);
    await File('evidence/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    rendered.dispose();
  });
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> fillPersonal(WidgetTester tester) async {
  for (final entry in {
    'Nombres *': 'Jaancarlos',
    'Apellidos *': 'Lengua Hernández',
    'Código de estudiante *': 'u20210842',
    'Correo institucional *': 'student@example.test',
  }.entries) {
    final field = find.byKey(ValueKey(entry.key));
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
  await tapVisible(tester, find.byKey(const ValueKey('Sede UTP *')));
  await tapVisible(tester, find.text('Lima Centro'));
  await tapVisible(tester, find.byKey(const ValueKey('Carrera profesional *')));
  await tapVisible(tester, find.text('Ingeniería de Sistemas'));
  await tapVisible(tester, find.byKey(const ValueKey('registrationConsent')));
}

void setupViewport(WidgetTester tester, {Size size = const Size(430, 932)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('es_PE');
    await (FontLoader(
      'PlusJakartaSans',
    )..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'))).load();
    await (FontLoader(
      'Michroma',
    )..addFont(rootBundle.load('assets/fonts/Michroma.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('student profile validation and password rules match registration', () {
    expect(validateStudentCode('u20210842'), isNull);
    expect(validateStudentCode('U123'), isNotNull);
    expect(validateName('   '), isNotNull);
    expect(validateEmail('correo@'), isNotNull);
    expect(
      passwordRequirements('Enfoque2026', 'Enfoque2026').every((v) => v),
      isTrue,
    );
    expect(passwordRequirements('enfoque2026', 'enfoque2026')[1], isFalse);
    expect(passwordRequirements('Enfoque2026', 'Otro2026').last, isFalse);
  });

  testWidgets(
    'registration preserves data, sends the profile, and waits for the matching verified account',
    (tester) async {
      setupViewport(tester);
      http.Request? signup;
      final verifications = <http.Request>[];
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/signup')) signup = request;
          if (request.url.path.endsWith('/verify')) {
            verifications.add(request);
            if (verifications.length == 1) {
              return http.Response(
                jsonEncode({
                  'code': 'otp_expired',
                  'msg': 'Token has expired or is invalid',
                }),
                403,
                request: request,
                headers: {
                  'content-type': 'application/json',
                  'x-supabase-api-version': '2024-01-01',
                },
              );
            }
            final verified = fixtures.sessionFor(fixtures.firstUser);
            (verified['user'] as Map)['email_confirmed_at'] =
                '2026-11-20T00:00:00Z';
            return http.Response(
              jsonEncode(verified),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(fixtures.sessionFor(fixtures.firstUser)['user']),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      await tester.runAsync(
        () => client.auth.signOut(scope: SignOutScope.local),
      );
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            enableCoachmarks: false,
            manageAccountLifecycle: false,
            preferences: preferences,
            cloud: client,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Crear una cuenta'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Continuar'),
            )
            .onPressed,
        isNull,
      );
      await capture(tester, 'registro-01-datos');
      await fillPersonal(tester);
      await tapVisible(tester, find.text('Continuar'));
      await capture(tester, 'registro-02-seguridad');
      await tapVisible(tester, find.byTooltip('Volver'));
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('Nombres *')))
            .controller!
            .text,
        'Jaancarlos',
      );
      await tapVisible(tester, find.text('Continuar'));
      await tester.enterText(
        find.byKey(const ValueKey('Contraseña *')),
        'Enfoque2026',
      );
      await tester.enterText(
        find.byKey(const ValueKey('Confirmar contraseña *')),
        'Otro2026',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Las contraseñas no coinciden'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Crear cuenta'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const ValueKey('Confirmar contraseña *')),
        'Enfoque2026',
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Crear cuenta'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        signup?.url.queryParameters['redirect_to'],
        'pe.edu.utp.enfoque://login-callback/',
      );
      final payload = jsonDecode(signup!.body) as Map;
      final data = payload['data'] as Map;
      expect(data['student_code'], 'U20210842');
      expect(data['campus'], 'Lima Centro');
      expect(data['career'], 'Ingeniería de Sistemas');
      expect(data['first_name'], 'Jaancarlos');
      expect(data.containsKey('password'), isFalse);
      expect(data['terms_accepted_at'], isNotNull);
      expect(client.auth.currentSession, isNull);
      expect(find.text('Revisa tu correo'), findsOneWidget);
      await capture(tester, 'registro-03-verificacion');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Verificar cuenta'),
            )
            .onPressed,
        isNull,
      );
      // Supabase Flutter forwards native callback failures to this auth stream.
      // ignore: invalid_use_of_internal_member
      client.auth.notifyException(
        const AuthException(
          'Email link is invalid or has expired',
          code: 'otp_expired',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Ingresa el código del correo para verificar tu cuenta',
        ),
        findsOneWidget,
      );
      expect(client.auth.currentSession, isNull);
      expect(find.textContaining('¡Todo listo'), findsNothing);
      final otherSession = fixtures.sessionFor(fixtures.secondUser);
      (otherSession['user'] as Map)['email'] = 'other@example.test';
      (otherSession['user'] as Map)['email_confirmed_at'] =
          '2026-11-20T00:00:00Z';
      await tester.runAsync(
        () => client.auth.setInitialSession(jsonEncode(otherSession)),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('La confirmación corresponde a otro correo'),
        findsOneWidget,
      );
      expect(find.byType(HomePage), findsNothing);
      await tester.runAsync(
        () => client.auth.signOut(scope: SignOutScope.local),
      );
      final code = find.byKey(const ValueKey('verificationCode'));
      await tester.ensureVisible(code);
      await tester.enterText(code, '123');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Verificar cuenta'),
            )
            .onPressed,
        isNull,
      );
      expect(verifications, isEmpty);
      await tester.enterText(code, '123456');
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Verificar cuenta'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El código es incorrecto o ha vencido'),
        findsOneWidget,
      );
      expect(find.textContaining('¡Todo listo'), findsNothing);
      expect(client.auth.currentSession, isNull);
      await tester.ensureVisible(code);
      await capture(tester, 'registro-03-codigo-incorrecto');
      await tester.enterText(code, '482193');
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Verificar cuenta'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(verifications.length, 2);
      expect(
        jsonDecode(verifications.last.body),
        containsPair('email', 'student@example.test'),
      );
      expect(
        jsonDecode(verifications.last.body),
        containsPair('token', '482193'),
      );
      expect(
        jsonDecode(verifications.last.body),
        containsPair('type', 'email'),
      );
      expect(find.text('¡Todo listo, Jaancarlos!'), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
      await capture(tester, 'registro-04-confirmacion');
      await tester.runAsync(() async {
        await tester.tap(find.text('Ir a iniciar sesión'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(client.auth.currentSession, isNull);
      expect(find.byType(RegistrationPage), findsNothing);
      expect(find.text('Iniciar sesión'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets('a failed confirmation email preserves data and allows retry', (
    tester,
  ) async {
    setupViewport(tester);
    var signupAttempts = 0;
    final client = (await tester.runAsync(
      () => fixtures.testClient((request) async {
        if (request.url.path.endsWith('/signup')) {
          signupAttempts++;
          if (signupAttempts == 1) {
            return http.Response(
              jsonEncode({
                'code': 'unexpected_failure',
                'msg': 'Error sending confirmation email',
              }),
              500,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(fixtures.sessionFor(fixtures.firstUser)['user']),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '{}',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    ))!;
    await tester.runAsync(() => client.auth.signOut(scope: SignOutScope.local));
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        theme: settings.theme,
        home: RegistrationPage(client: client),
      ),
    );
    await fillPersonal(tester);
    await tapVisible(tester, find.text('Continuar'));
    await tester.enterText(
      find.byKey(const ValueKey('Contraseña *')),
      'Enfoque2026',
    );
    await tester.enterText(
      find.byKey(const ValueKey('Confirmar contraseña *')),
      'Enfoque2026',
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Crear cuenta'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(signupAttempts, 1);
    expect(
      find.text(
        'No pudimos enviar el correo de confirmación. Vuelve a intentarlo más tarde.',
      ),
      findsOneWidget,
    );
    expect(find.text('Revisa tu correo'), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('Contraseña *')))
          .controller!
          .text,
      'Enfoque2026',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Crear cuenta'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Crear cuenta'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(signupAttempts, 2);
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    settings.dispose();
    await tester.runAsync(client.dispose);
  });

  testWidgets(
    'sign-in shows credential errors without asking to confirm an already verified email',
    (tester) async {
      setupViewport(tester);
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/token')) {
            return http.Response(
              jsonEncode({
                'code': 'invalid_credentials',
                'msg': 'Invalid login credentials',
              }),
              400,
              request: request,
              headers: {
                'content-type': 'application/json',
                'x-supabase-api-version': '2024-01-01',
              },
            );
          }
          return http.Response(
            '{}',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      await tester.runAsync(
        () => client.auth.signOut(scope: SignOutScope.local),
      );
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: AuthPage(client: client),
        ),
      );
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'student@example.test',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'WrongPassword123',
      );
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        find.text(
          'El correo o la contraseña no coinciden. Revisa ambos e inténtalo nuevamente.',
        ),
        findsOneWidget,
      );
      expect(client.auth.currentSession, isNull);
      expect(find.textContaining('confirmación del correo'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets(
    'an unconfirmed account resumes verification and can request another signup code',
    (tester) async {
      setupViewport(tester);
      final resends = <http.Request>[];
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/token')) {
            return http.Response(
              jsonEncode({
                'code': 'email_not_confirmed',
                'msg': 'Email not confirmed',
              }),
              400,
              request: request,
              headers: {
                'content-type': 'application/json',
                'x-supabase-api-version': '2024-01-01',
              },
            );
          }
          if (request.url.path.endsWith('/resend')) resends.add(request);
          if (request.url.path.endsWith('/verify')) {
            final session = fixtures.sessionFor(fixtures.firstUser);
            (session['user'] as Map)['email_confirmed_at'] =
                '2026-11-20T00:00:00Z';
            return http.Response(
              jsonEncode(session),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{}',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      await tester.runAsync(
        () => client.auth.signOut(scope: SignOutScope.local),
      );
      await tester.pumpWidget(
        EnfoqueApp(
          enableCoachmarks: false,
          manageAccountLifecycle: false,
          preferences: await SharedPreferences.getInstance(),
          cloud: client,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'student@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'Enfoque2026');
      // The sign-in future intentionally waits for the verification route to close.
      await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Revisa tu correo'), findsOneWidget);
      final code = find.byKey(const ValueKey('verificationCode'));
      await tester.ensureVisible(code);
      await tester.enterText(code, '123456');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reenviar código'));
      await tester.tap(find.text('Reenviar código'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(resends.length, 1);
      expect(jsonDecode(resends.single.body), containsPair('type', 'signup'));
      expect(
        jsonDecode(resends.single.body),
        containsPair('email', 'student@example.test'),
      );
      await tapVisible(tester, find.text('Entendido'));
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Reenviar código'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.widget<TextField>(code).controller!.text, isEmpty);
      await tester.ensureVisible(code);
      await tester.enterText(code, '482193');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verificar cuenta'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡Tu cuenta está lista!'), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
      await tester.tap(find.text('Ir a iniciar sesión'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(client.auth.currentSession, isNull);
      expect(find.byType(RegistrationPage), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Iniciar sesión'),
            )
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets(
    'six code cells support paste and large text with the keyboard open',
    (tester) async {
      setupViewport(tester, size: const Size(360, 800));
      final client = (await tester.runAsync(
        () => fixtures.testClient(
          (request) async => http.Response('{}', 200, request: request),
        ),
      ))!;
      await tester.runAsync(
        () => client.auth.signOut(scope: SignOutScope.local),
      );
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(2),
              viewInsets: EdgeInsets.only(bottom: 220),
            ),
            child: RegistrationPage(
              client: client,
              verificationEmail: 'student@example.test',
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('verificationCode'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '48a21937');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, '482193');
      expect(
        tester.widget<TextField>(field).autofillHints,
        contains(AutofillHints.oneTimeCode),
      );
      expect(
        find.bySemanticsLabel('Código de verificación de seis dígitos'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets(
    'an existing account can save its own profile without registering again',
    (tester) async {
      setupViewport(tester);
      http.Request? upsert;
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/student_profiles')) upsert = request;
          return http.Response('', 201, request: request);
        }),
      ))!;
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          home: RegistrationPage(client: client, profileOnly: true),
        ),
      );
      await fillPersonal(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('Guardar perfil'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(upsert?.method, 'POST');
      final data = jsonDecode(upsert!.body) as Map;
      expect(data['id'], fixtures.firstUser);
      expect(data['student_code'], 'U20210842');
      expect(data.containsKey('password'), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets(
    'registration supports 200 percent text and the selectors on a narrow screen',
    (tester) async {
      setupViewport(tester, size: const Size(320, 640));
      final client = (await tester.runAsync(
        () => fixtures.testClient(
          (request) async => http.Response('{}', 200, request: request),
        ),
      ))!;
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          theme: settings.theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: RegistrationPage(client: client),
        ),
      );
      await tapVisible(
        tester,
        find.byKey(const ValueKey('Carrera profesional *')),
      );
      await tapVisible(tester, find.text('Administración de Empresas'));
      expect(find.text('Administración de Empresas'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('Nombres *')));
      await tester.enterText(find.byKey(const ValueKey('Nombres *')), 'Ana');
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      await tester.runAsync(client.dispose);
    },
  );
}
