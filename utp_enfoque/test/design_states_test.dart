import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/accessibility_page.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_form.dart';
import 'package:utp_enfoque/activity_store.dart';
import 'package:utp_enfoque/app_theme.dart';
import 'package:utp_enfoque/coachmark.dart';
import 'package:utp_enfoque/main.dart';
import 'cloud_activity_store_test.dart' as fixtures;
import 'registration_flow_test.dart'
    show setupViewport, tapVisible, capture, captureKey;
import 'account_lifecycle_test.dart' show drain;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('all eight accessibility combinations, preview and reset', (
    tester,
  ) async {
    setupViewport(tester);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    for (var mask = 0; mask < 8; mask++) {
      SharedPreferences.setMockInitialValues({
        'largeText': mask & 1 != 0,
        'highContrast': mask & 2 != 0,
        'reduceMotion': mask & 4 != 0,
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            key: ValueKey(mask),
            preferences: prefs,
            enableCoachmarks: false,
            manageAccountLifecycle: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Perfil'));
      // Lazy list rows finish measuring at the enlarged text size after a frame.
      for (
        var i = 0;
        i < 15 && find.text('Accesibilidad').hitTestable().evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Accesibilidad').hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.text('Activado'),
        findsNWidgets(
          [mask & 1 != 0, mask & 2 != 0, mask & 4 != 0].where((b) => b).length,
        ),
      );
      final reset = find.widgetWithText(OutlinedButton, 'Restablecer ajustes');
      expect(tester.widget<OutlinedButton>(reset).onPressed == null, mask == 0);
      await capture(tester, 'figma-accesibilidad-$mask');
      await tapVisible(tester, find.text('Ver vista previa'));
      expect(find.text(mask & 1 != 0 ? '200 %' : '100 %'), findsOneWidget);
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(AccessibilityPreview)),
        ),
        mask & 4 != 0,
      );
      expect(
        Theme.of(
          tester.element(find.byType(AccessibilityPreview)),
        ).colorScheme.primary,
        mask & 2 != 0 ? ink : brand,
      );
      await capture(tester, 'figma-vista-previa-$mask');
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.text('Volver a ajustes'));
      if (mask != 0) {
        await tapVisible(tester, reset);
        expect(prefs.getBool('largeText'), false);
        expect(prefs.getBool('highContrast'), false);
        expect(prefs.getBool('reduceMotion'), false);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('coachmarks appear once and support closing and replay', (
    tester,
  ) async {
    setupViewport(tester);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    final activity = Activity(
      id: Activity.newId(),
      title: 'Prueba de guías',
      course: courses.first,
      type: 'Tarea',
      priority: 'Alta',
      dueAt: DateTime.now().add(const Duration(days: 1)),
    );
    SharedPreferences.setMockInitialValues({
      ActivityStore.storageKey: jsonEncode([activity.toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: EnfoqueApp(preferences: prefs, manageAccountLifecycle: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Agrega tu primera actividad'), findsOneWidget);
    await capture(tester, 'figma-coachmark-agregar');
    await tapVisible(tester, find.text('Entendido'));
    expect(prefs.getBool(Coachmark.key('local', 'agregar')), true);
    await tester.tap(find.byTooltip('Agregar actividad'));
    await tester.pumpAndSettle();
    // Real gestures stop once the modal opens; ensureVisible would keep moving
    // the underlying form programmatically after the guide has measured it.
    for (
      var i = 0;
      i < 10 && find.text('Activa un recordatorio').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    expect(find.text('Activa un recordatorio'), findsOneWidget);
    await capture(tester, 'figma-coachmark-recordatorio');
    await tester.tap(find.byTooltip('Cerrar guía'));
    await tester.pumpAndSettle();
    expect(prefs.getBool(Coachmark.key('local', 'recordatorio')), true);
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Cancelar'));
    if (find.text('Descartar').evaluate().isNotEmpty) {
      await tapVisible(tester, find.text('Descartar'));
    }
    await tapVisible(tester, find.text(activity.title));
    await tester.scrollUntilVisible(
      find.text('Marcar como completada'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Marca tu actividad como completada'), findsOneWidget);
    await capture(tester, 'figma-coachmark-completar');
    await tapVisible(tester, find.text('Entendido'));
    expect(prefs.getBool(Coachmark.key('local', 'completar')), true);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Agrega tu primera actividad'), findsNothing);
    await tapVisible(tester, find.text('Perfil'));
    for (
      var i = 0;
      i < 12 && find.text('Ayuda y soporte').hitTestable().evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -160));
      await tester.pumpAndSettle();
    }
    await tapVisible(tester, find.text('Ayuda y soporte'));
    await tapVisible(tester, find.text('Volver a mostrar las guías'));
    expect(find.text('Agrega tu primera actividad'), findsOneWidget);
    await tapVisible(tester, find.text('Entendido'));
    expect(prefs.getBool(Coachmark.key('local', 'recordatorio')), isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'completion feedback auto-dismisses at four seconds and can be closed',
    (tester) async {
      setupViewport(tester);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      final activity = Activity(
        id: Activity.newId(),
        title: 'Validar aviso',
        course: courses.first,
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime.now().add(const Duration(days: 1)),
      );
      SharedPreferences.setMockInitialValues({
        ActivityStore.storageKey: jsonEncode([activity.toJson()]),
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: prefs,
            enableCoachmarks: false,
            manageAccountLifecycle: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(activity.title),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text(activity.title));
      await tester.scrollUntilVisible(
        find.text('Marcar como completada'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text('Marcar como completada'));
      expect(find.text('Detalle de actividad'), findsNothing);
      expect(find.text('Deshacer'), findsOneWidget);
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.duration, const Duration(seconds: 4));
      expect(snack.persist, false);
      await capture(tester, 'figma-actividad-completada');
      await tester.pump(const Duration(milliseconds: 4500));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsNothing);
      expect(find.text(activity.title), findsNothing);
      await tapVisible(tester, find.text('Progreso'));
      await tapVisible(tester, find.text(activity.title));
      await tapVisible(tester, find.text('Volver a pendientes'));
      expect(find.text('Deshacer'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar confirmación'));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'completion remains available to a screen reader and supports enlarged text',
    (tester) async {
      setupViewport(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final activity = Activity(
        id: Activity.newId(),
        title: 'Aviso accesible',
        course: courses.first,
        type: 'Tarea',
        priority: 'Media',
        dueAt: DateTime.now().add(const Duration(days: 1)),
      );
      SharedPreferences.setMockInitialValues({
        'largeText': true,
        ActivityStore.storageKey: jsonEncode([activity.toJson()]),
      });
      await tester.pumpWidget(
        EnfoqueApp(
          preferences: await SharedPreferences.getInstance(),
          enableCoachmarks: false,
          manageAccountLifecycle: false,
        ),
      );
      await tester.pumpAndSettle();
      for (final label in [activity.title, 'Marcar como completada']) {
        final target = find.text(label).hitTestable();
        for (var i = 0; i < 15 && target.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -180));
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, true);
      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar confirmación'));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'offline save preserves the form and retries without duplicating the activity',
    (tester) async {
      setupViewport(tester);
      var offline = true;
      final writes = <Map<String, dynamic>>[];
      final activity = Activity(
        id: Activity.newId(),
        title: 'Entrega sin conexión',
        course: courses.first,
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime.now().add(const Duration(days: 2)),
      );
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/activities')) {
            if (offline) throw http.ClientException('offline');
            writes.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response('', 201, request: request);
          }
          return http.Response(
            request.url.path.endsWith('/activities')
                ? jsonEncode([activity.toJson()])
                : 'null',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
            manageAccountLifecycle: false,
          ),
        ),
      );
      await drain(tester);
      await tapVisible(tester, find.text(activity.title));
      await tapVisible(tester, find.text('Editar actividad'));
      final title = find
          .descendant(
            of: find.byType(ActivityForm),
            matching: find.byType(TextFormField),
          )
          .first;
      await tester.enterText(title, 'Datos conservados');
      await tapVisible(tester, find.text('Guardar actividad'));
      for (
        var i = 0;
        i < 12 && find.text('Sin conexión').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(seconds: 1));
        await drain(tester);
      }
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(title).controller!.text,
        'Datos conservados',
      );
      expect(writes, isEmpty);
      await capture(tester, 'figma-estado-sin-conexion');
      offline = false;
      await tapVisible(tester, find.text('Reintentar guardado'));
      await drain(tester);
      expect(find.byType(ActivityForm), findsNothing);
      expect(writes, hasLength(1));
      expect(writes.single['id'], activity.id);
      expect(writes.single['title'], 'Datos conservados');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    },
  );

  testWidgets('guides remain readable with enlarged text and reduced motion', (
    tester,
  ) async {
    setupViewport(tester);
    SharedPreferences.setMockInitialValues({
      'largeText': true,
      'reduceMotion': true,
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      EnfoqueApp(preferences: prefs, manageAccountLifecycle: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Agrega tu primera actividad'), findsOneWidget);
    await tapVisible(tester, find.text('Entendido'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'loading can be cancelled and a late reply cannot overwrite retry state',
    (tester) async {
      setupViewport(tester);
      final delayed = Completer<void>();
      var first = true;
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/activities') && first) {
            first = false;
            await delayed.future;
          }
          return http.Response(
            request.url.path.endsWith('/activities') ? '[]' : 'null',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
            enableCoachmarks: false,
            manageAccountLifecycle: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cargando actividades…'), findsOneWidget);
      await capture(tester, 'figma-estado-cargando');
      await tester.scrollUntilVisible(
        find.text('Cancelar carga'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text('Cancelar carga'));
      delayed.complete();
      await drain(tester);
      expect(
        find.text('Carga cancelada. Puedes volver a intentarlo.'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Reintentar'));
      await drain(tester);
      expect(find.text('Aún no tienes actividades'), findsOneWidget);
      await capture(tester, 'figma-estado-vacio');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    },
  );
}
