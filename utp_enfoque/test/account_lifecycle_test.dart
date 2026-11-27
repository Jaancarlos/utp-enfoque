import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/account_lifecycle_service.dart';
import 'package:utp_enfoque/account_pages.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/main.dart';
import 'package:utp_enfoque/reminder_service.dart';
import 'cloud_activity_store_test.dart' as fixtures;
import 'registration_flow_test.dart'
    show setupViewport, tapVisible, capture, captureKey;
import 'reminder_fakes.dart';

class LifecycleServer {
  final requests = <http.Request>[];
  String status = 'active';
  bool wrongOwner = false, failRpc = false, canCancel = true;
  String? stateErrorCode;
  bool lifecycleTableExists = false;
  bool lifecycleTableDenied = false;
  final stamp = DateTime.now().toUtc();
  Map<String, dynamic> get state => {
    'status': status,
    if (status == 'pending_deletion') ...{
      'request_id': 'request-test-001',
      'requested_at': stamp.toIso8601String(),
      'delete_after': stamp.add(const Duration(days: 30)).toIso8601String(),
      'can_cancel': canCancel,
    },
  };
  Map<String, dynamic> get session {
    final result = fixtures.sessionFor(
      wrongOwner ? fixtures.secondUser : fixtures.firstUser,
    );
    (result['user'] as Map)['user_metadata'] = {
      'first_name': 'Jaancarlos',
      'last_name': 'Lengua',
    };
    return result;
  }

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    http.Response reply(Object? value, [int status = 200]) => http.Response(
      jsonEncode(value),
      status,
      request: request,
      headers: {
        'content-type': 'application/json',
        'x-supabase-api-version': '2024-01-01',
      },
    );
    if (request.url.path.endsWith('/token')) {
      if ((jsonDecode(request.body) as Map)['password'] != 'Current2026') {
        return reply({
          'code': 'invalid_credentials',
          'msg': 'Invalid credentials',
        }, 400);
      }
      return reply(session);
    }
    if (request.url.path.endsWith('/get_account_state')) {
      if (stateErrorCode != null) {
        return reply({
          'code': stateErrorCode,
          'message': stateErrorCode == 'PGRST202'
              ? 'Could not find the function public.get_account_state without parameters in the schema cache'
              : 'State request rejected',
        }, stateErrorCode == 'PGRST202' ? 404 : 403);
      }
      return reply(state);
    }
    if (request.url.path.endsWith('/account_lifecycle')) {
      if (lifecycleTableDenied) {
        return reply({
          'code': '42501',
          'message': 'permission denied for table account_lifecycle',
        }, 403);
      }
      return lifecycleTableExists
          ? reply([], 200)
          : reply({
              'code': 'PGRST205',
              'message':
                  'Could not find the table public.account_lifecycle in the schema cache',
            }, 404);
    }
    if (request.url.path.endsWith('/change_account_state')) {
      if (failRpc) {
        return reply({
          'code': '42501',
          'message': 'Authentication required',
        }, 403);
      }
      final action = (jsonDecode(request.body) as Map)['p_action'];
      status = switch (action) {
        'request_deletion' => 'pending_deletion',
        'deactivate' => 'deactivated',
        _ => 'active',
      };
      return reply(state);
    }
    if (request.url.path.endsWith('/student_profiles')) {
      return reply({
        'id': fixtures.firstUser,
        'first_name': 'Jaancarlos',
        'last_name': 'Lengua',
        'student_code': 'U20210842',
        'campus': 'Lima Centro',
        'career': 'Ingeniería de Sistemas',
        'terms_accepted_at': stamp.toIso8601String(),
      });
    }
    if (request.url.path.endsWith('/activities')) return reply([]);
    return reply({});
  }

  int get changes => requests
      .where((r) => r.url.path.endsWith('/change_account_state'))
      .length;
}

Future<void> drain(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 70)),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String text) async {
  await tester.pumpAndSettle();
  final finder = find.widgetWithText(FilledButton, text).last;
  await tester.scrollUntilVisible(
    finder,
    180,
    scrollable: find
        .descendant(
          of: find.byType(SingleChildScrollView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(finder);
  await drain(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    await initializeDateFormatting('es_PE');
    for (final e in {
      'PlusJakartaSans': 'assets/fonts/PlusJakartaSans.ttf',
      'Michroma': 'assets/fonts/Michroma.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(e.key)..addFont(rootBundle.load(e.value))).load();
    }
  });
  test('account parser rejects missing or incomplete server state', () {
    expect(
      () => AccountState.fromJson({}),
      throwsA(isA<AccountStateException>()),
    );
    expect(
      () => AccountState.fromJson({'status': 'pending_deletion'}),
      throwsA(isA<AccountStateException>()),
    );
    expect(AccountState.fromJson({'status': 'active'}).active, isTrue);
  });
  testWidgets(
    'missing optional lifecycle API allows activities and clearly disables account actions',
    (tester) async {
      setupViewport(tester);
      final server = LifecycleServer()..stateErrorCode = 'PGRST202';
      final client = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
          ),
        ),
      );
      await drain(tester);
      expect(find.text('Hola, Jaancarlos'), findsOneWidget);
      expect(
        server.requests.any((r) => r.url.path.endsWith('/activities')),
        true,
      );
      await tapVisible(tester, find.text('Perfil'));
      await tapVisible(tester, find.text('Cuenta institucional'));
      expect(find.text('Gestión de cuenta en preparación'), findsOneWidget);
      final before = server.requests.length;
      await tapVisible(tester, find.text('Eliminar cuenta de UTP Enfoque'));
      await tapVisible(tester, find.text('Desactivar temporalmente'));
      expect(find.text('Gestión de cuenta en preparación'), findsOneWidget);
      expect(find.text('Confirma tu solicitud'), findsNothing);
      expect(server.requests.length, before);
      expect(server.changes, 0);
      await capture(tester, 'cuenta-pendiente-0.1.11');
      await tapVisible(tester, find.text('Volver al perfil'));
      await tapVisible(tester, find.text('Inicio'));
      server.stateErrorCode = null;
      server.status = 'deactivated';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await drain(tester);
      expect(find.text('Cuenta desactivada'), findsOneWidget);
      expect(find.text('PORTAL ESTUDIANTE'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    },
  );
  for (final code in ['42501', 'PGRST301', 'XX000']) {
    testWidgets(
      'state error $code cannot grant compatibility access and can retry',
      (tester) async {
        setupViewport(tester);
        final server = LifecycleServer()..stateErrorCode = code;
        final client = (await tester.runAsync(
          () => fixtures.testClient(server.handle),
        ))!;
        await tester.pumpWidget(
          EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
          ),
        );
        await drain(tester);
        expect(find.text('PORTAL ESTUDIANTE'), findsNothing);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(
          server.requests.any((r) => r.url.path.endsWith('/activities')),
          false,
        );
        server.stateErrorCode = null;
        await tapVisible(tester, find.text('Reintentar'));
        await drain(tester);
        expect(find.text('Hola, Jaancarlos'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      },
    );
  }
  for (final status in ['deactivated', 'pending_deletion']) {
    testWidgets(
      'a known $status account cannot fall back after a missing API reply',
      (tester) async {
        setupViewport(tester);
        final server = LifecycleServer()..status = status;
        final client = (await tester.runAsync(
          () => fixtures.testClient(server.handle),
        ))!;
        await tester.pumpWidget(
          EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
          ),
        );
        await drain(tester);
        server.stateErrorCode = 'PGRST202';
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await drain(tester);
        expect(
          find.text(
            status == 'deactivated'
                ? 'Cuenta desactivada'
                : 'Eliminación programada',
          ),
          findsOneWidget,
        );
        expect(find.text('PORTAL ESTUDIANTE'), findsNothing);
        expect(
          server.requests.any((r) => r.url.path.endsWith('/activities')),
          false,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      },
    );
  }
  for (final denied in [false, true]) {
    testWidgets(
      'missing RPC with existing lifecycle schema (denied=$denied) remains blocked',
      (tester) async {
        setupViewport(tester);
        final server = LifecycleServer()
          ..stateErrorCode = 'PGRST202'
          ..lifecycleTableExists = true
          ..lifecycleTableDenied = denied;
        final client = (await tester.runAsync(
          () => fixtures.testClient(server.handle),
        ))!;
        await tester.pumpWidget(
          EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
          ),
        );
        await drain(tester);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('PORTAL ESTUDIANTE'), findsNothing);
        expect(
          server.requests.any((r) => r.url.path.endsWith('/activities')),
          false,
        );
        final schemaRequest = server.requests.singleWhere(
          (r) => r.url.path.endsWith('/account_lifecycle'),
        );
        expect(schemaRequest.url.queryParameters['limit'], '0');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      },
    );
  }
  testWidgets(
    'expired grace period disables cancellation until confirmed deletion',
    (tester) async {
      setupViewport(tester);
      final server = LifecycleServer()
        ..status = 'pending_deletion'
        ..canCancel = false;
      final client = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      await tester.pumpWidget(
        EnfoqueApp(
          preferences: await SharedPreferences.getInstance(),
          cloud: client,
          enableCoachmarks: false,
        ),
      );
      await drain(tester);
      expect(find.text('Plazo de cancelación finalizado'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Cancelar solicitud'),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Cuenta eliminada'), findsNothing);
      server.status = 'deleted';
      await tapVisible(tester, find.text('Actualizar estado'));
      await drain(tester);
      expect(find.text('Cuenta eliminada'), findsOneWidget);
      expect(server.changes, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    },
  );
  test(
    'scheduling reauthenticates only the owner and preserves app session',
    () async {
      final server = LifecycleServer();
      final app = await fixtures.testClient(server.handle),
          temporary = await fixtures.testClient(server.handle);
      final original = app.auth.currentSession;
      final state = await AccountLifecycleService(
        clientFactory: () => temporary,
      ).passwordAction(app, 'request_deletion', 'Current2026');
      expect(state.status, 'pending_deletion');
      expect(
        state.deleteAfter!.difference(state.requestedAt!),
        const Duration(days: 30),
      );
      expect(app.auth.currentSession, same(original));
      expect(temporary.auth.currentSession, isNull);
      final request = server.requests.singleWhere(
        (r) => r.url.path.endsWith('/change_account_state'),
      );
      expect(jsonDecode(request.body), {'p_action': 'request_deletion'});
      await app.dispose();
    },
  );
  for (final kind in ['password', 'owner', 'rpc']) {
    test(
      'rejected $kind preserves account and clears temporary auth',
      () async {
        final server = LifecycleServer()
          ..wrongOwner = kind == 'owner'
          ..failRpc = kind == 'rpc';
        final app = await fixtures.testClient(server.handle),
            temporary = await fixtures.testClient(server.handle);
        await expectLater(
          AccountLifecycleService(
            clientFactory: () => temporary,
          ).passwordAction(
            app,
            'deactivate',
            kind == 'password' ? 'Wrong2026' : 'Current2026',
          ),
          throwsA(isA<AccountStateException>()),
        );
        expect(server.changes, kind == 'rpc' ? 1 : 0);
        expect(server.status, 'active');
        expect(app.auth.currentUser?.id, fixtures.firstUser);
        expect(temporary.auth.currentSession, isNull);
        await app.dispose();
      },
    );
  }
  testWidgets(
    'confirmation, password error, scheduling, receipt and cancellation',
    (tester) async {
      setupViewport(tester);
      final server = LifecycleServer();
      final app = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend();
      final service = ReminderService(prefs, backend);
      await service.initialize();
      final temporary = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      final temporary2 = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      var calls = 0;
      final lifecycle = AccountLifecycleService(
        clientFactory: () => calls++ == 0 ? temporary : temporary2,
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: prefs,
            cloud: app,
            reminders: service,
            lifecycleService: lifecycle,
            enableCoachmarks: false,
          ),
        ),
      );
      await drain(tester);
      await tapVisible(tester, find.text('Perfil'));
      await capture(tester, 'figma-01-perfil');
      await tapVisible(tester, find.text('Cuenta institucional'));
      await capture(tester, 'figma-02-cuenta');
      await tapVisible(tester, find.text('Eliminar cuenta de UTP Enfoque'));
      await capture(tester, 'figma-03-advertencia');
      await press(tester, 'Continuar con la eliminación');
      final word = find.byKey(const ValueKey('deleteConfirmationWord'));
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Programar eliminación'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Programar eliminación'),
            )
            .onPressed,
        isNull,
      );
      for (var i = 1; i <= 8; i++) {
        await tester.enterText(word, 'ELIMINAR'.substring(0, i));
        await tester.pump();
        expect(
          find.text(
            i == 8 ? 'Confirmación correcta' : '$i de 8 letras ingresadas',
          ),
          findsOneWidget,
        );
      }
      await capture(tester, 'figma-04-confirmacion');
      await press(tester, 'Programar eliminación');
      await tester.enterText(
        find.byKey(const ValueKey('deleteAccountPassword')),
        'Wrong2026',
      );
      await press(tester, 'Programar eliminación');
      expect(find.text('La contraseña actual no es correcta.'), findsOneWidget);
      expect(server.changes, 0);
      await press(tester, 'Programar eliminación');
      await tester.enterText(
        find.byKey(const ValueKey('deleteAccountPassword')),
        'Current2026',
      );
      await service.synchronize(fixtures.firstUser, [
        Activity(
          id: Activity.newId(),
          title: 'Aviso de prueba',
          course: courses.first,
          type: 'Tarea',
          priority: 'Alta',
          dueAt: DateTime.now().add(const Duration(days: 1)),
          reminderMinutes: 60,
        ),
      ]);
      expect(backend.scheduled, isNotEmpty);
      await press(tester, 'Programar eliminación');
      expect(find.text('Eliminación programada'), findsOneWidget);
      expect(backend.scheduled, isEmpty);
      await capture(tester, 'figma-05-programada');
      await tapVisible(tester, find.text('Ver comprobante'));
      await capture(tester, 'figma-06-comprobante');
      await tapVisible(tester, find.text('Ver versión en texto'));
      expect(find.byType(SelectableText), findsOneWidget);
      await tapVisible(tester, find.text('Cancelar solicitud'));
      expect(find.text('¿Cancelar la eliminación?'), findsOneWidget);
      await capture(tester, 'figma-07-cancelar');
      await press(tester, 'Sí, cancelar solicitud');
      expect(find.text('Solicitud cancelada'), findsOneWidget);
      await capture(tester, 'figma-08-cancelada');
      await press(tester, 'Volver a mi cuenta');
      expect(find.text('Hola, Jaancarlos'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      service.dispose();
      await tester.runAsync(app.dispose);
    },
  );
  testWidgets(
    'deactivated state survives reopening and supports reactivation',
    (tester) async {
      setupViewport(tester);
      final server = LifecycleServer()..status = 'deactivated';
      final app = (await tester.runAsync(
        () => fixtures.testClient(server.handle),
      ))!;
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: app,
            enableCoachmarks: false,
          ),
        ),
      );
      await drain(tester);
      expect(find.text('Cuenta desactivada'), findsOneWidget);
      await capture(tester, 'figma-09-desactivada');
      await press(tester, 'Reactivar cuenta');
      expect(find.text('PORTAL ESTUDIANTE'), findsOneWidget);
      expect(server.status, 'active');
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(app.dispose);
    },
  );
  testWidgets('confirmation supports large text and keyboard', (tester) async {
    setupViewport(tester, size: const Size(360, 800));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final server = LifecycleServer(),
        app = (await tester.runAsync(
          () => fixtures.testClient(LifecycleServer().handle),
        ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountPage(
          client: app,
          service: AccountLifecycleService(),
          name: 'Jaancarlos Lengua',
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Eliminar cuenta de UTP Enfoque'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapVisible(tester, find.text('Eliminar cuenta de UTP Enfoque'));
    await press(tester, 'Continuar con la eliminación');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(
      find.byKey(const ValueKey('deleteConfirmationWord')),
      'ELIMINAR',
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Programar eliminación'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    expect(server.changes, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(app.dispose);
  });
}
