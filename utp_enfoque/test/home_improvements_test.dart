import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_store.dart';
import 'package:utp_enfoque/app_theme.dart';
import 'package:utp_enfoque/home_page.dart';
import 'package:utp_enfoque/main.dart';
import 'package:utp_enfoque/reminder_service.dart';
import 'package:utp_enfoque/voice_panel.dart';

import 'cloud_activity_store_test.dart' as fixtures;
import 'registration_flow_test.dart'
    show capture, captureKey, setupViewport, tapVisible;
import 'reminder_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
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

  Future<void> settleNetwork(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'home uses the first profile name, refreshes it after editing and highlights the selected navigation item',
    (tester) async {
      setupViewport(tester);
      var failProfile = true;
      var profile = <String, dynamic>{
        'id': fixtures.firstUser,
        'first_name': 'Jaancarlos Alberto',
        'last_name': 'Lengua Hernández',
        'student_code': 'U20210842',
        'campus': 'Lima Centro',
        'career': 'Ingeniería de Sistemas',
        'terms_accepted_at': '2026-11-20T00:00:00Z',
      };
      final client = (await tester.runAsync(
        () => fixtures.testClient((request) async {
          if (request.url.path.endsWith('/student_profiles')) {
            if (request.method == 'POST') {
              profile = Map<String, dynamic>.from(
                jsonDecode(request.body) as Map,
              );
              return http.Response('', 201, request: request);
            }
            return http.Response(
              failProfile ? '{"message":"offline"}' : jsonEncode(profile),
              failProfile ? 500 : 200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      final session = fixtures.sessionFor(fixtures.firstUser);
      (session['user'] as Map)['user_metadata'] = {'first_name': 'Ana María'};
      await tester.runAsync(
        () => client.auth.setInitialSession(jsonEncode(session)),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: EnfoqueApp(
            enableCoachmarks: false,
            manageAccountLifecycle: false,
            preferences: await SharedPreferences.getInstance(),
            cloud: client,
          ),
        ),
      );
      await settleNetwork(tester);
      expect(find.text('Hola, Ana'), findsOneWidget);
      expect(find.text('Hola, estudiante'), findsNothing);
      await tab(tester, 'Perfil');
      failProfile = false;
      await tapVisible(tester, find.text('Reintentar perfil'));
      await settleNetwork(tester);
      await tab(tester, 'Inicio');
      expect(find.text('Hola, Jaancarlos'), findsOneWidget);
      const labels = ['Inicio', 'Entregas', 'Progreso', 'Perfil'];
      for (var index = 0; index < labels.length; index++) {
        await tab(tester, labels[index]);
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, index);
        final colors = Theme.of(
          tester.element(find.byType(HomePage)),
        ).colorScheme;
        for (final destination
            in bar.destinations.cast<NavigationDestination>()) {
          expect(
            (destination.icon as DesignIcon).color,
            colors.onSurfaceVariant,
          );
          expect(
            (destination.selectedIcon as DesignIcon).color,
            colors.primary,
          );
        }
        await capture(
          tester,
          'inicio-0${index + 1}-${labels[index].toLowerCase()}',
        );
      }
      await tapVisible(tester, find.text('Datos académicos'));
      final names = find.byKey(const ValueKey('Nombres *'));
      await tester.ensureVisible(names);
      await tester.enterText(names, 'Lucía Elena');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar perfil'));
      await settleNetwork(tester);
      await settleNetwork(tester);
      await tab(tester, 'Inicio');
      expect(find.text('Hola, Lucía'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(client.dispose);
    },
  );

  Future<
    ({
      SharedPreferences prefs,
      ReminderService service,
      FakeReminderBackend backend,
      Activity activity,
    })
  >
  local(
    WidgetTester tester, {
    Duration due = const Duration(hours: 2),
    bool coldTap = false,
  }) async {
    setupViewport(tester);
    final activity = Activity(
      id: Activity.newId(),
      title: 'Entrega con aviso',
      course: courses.first,
      type: 'Tarea',
      priority: 'Media',
      dueAt: DateTime.now().add(due),
    );
    SharedPreferences.setMockInitialValues({
      ActivityStore.storageKey: jsonEncode([activity.toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    final backend = FakeReminderBackend();
    final service = ReminderService(prefs, backend);
    await service.initialize();
    if (coldTap) {
      backend.tap?.call(ReminderTarget('local', activity.id).encode());
    }
    await tester.pumpWidget(
      EnfoqueApp(
        enableCoachmarks: false,
        manageAccountLifecycle: false,
        preferences: prefs,
        reminders: service,
      ),
    );
    await tester.pumpAndSettle();
    return (
      prefs: prefs,
      service: service,
      backend: backend,
      activity: activity,
    );
  }

  testWidgets(
    'a reminder opens the matching detail after startup and refuses another account or a removed task',
    (tester) async {
      final data = await local(tester, coldTap: true);
      expect(find.text('Detalle de actividad'), findsOneWidget);
      expect(find.text(data.activity.title), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      data.backend.tap?.call(
        ReminderTarget('another-user', data.activity.id).encode(),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Este recordatorio corresponde a otra cuenta.'),
        findsOneWidget,
      );
      expect(find.text('Detalle de actividad'), findsNothing);
      ScaffoldMessenger.of(
        tester.element(find.byType(HomePage)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      data.backend.tap?.call(
        const ReminderTarget('local', 'removed-task').encode(),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('La actividad del recordatorio ya no está disponible.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );

  testWidgets(
    'the form schedules an edited task and completion, undo and deletion keep the alarm consistent',
    (tester) async {
      final data = await local(tester);
      await tester.tap(find.text(data.activity.title));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Editar actividad'));
      await tester.enterText(
        find.byType(TextFormField).first,
        'Entrega actualizada',
      );
      final reminder = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(reminder);
      await tester.tap(reminder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 hora antes').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(data.backend.scheduled.length, 1);
      expect(
        data.backend.scheduled.values.single.activity.title,
        'Entrega actualizada',
      );
      expect(data.backend.permissionRequests, 1);
      await tapVisible(tester, find.text('Marcar como completada'));
      expect(data.backend.scheduled, isEmpty);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(data.backend.scheduled.length, 1);
      await tapVisible(tester, find.text('Entrega actualizada'));
      await tapVisible(tester, find.text('Eliminar actividad'));
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(data.backend.scheduled, isEmpty);
      expect(
        jsonDecode(data.prefs.getString(ActivityStore.storageKey)!),
        isEmpty,
      );
      expect(find.text('Detalle de actividad'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );

  testWidgets(
    'the form rejects a reminder time already passed before asking for permissions',
    (tester) async {
      final data = await local(tester, due: const Duration(minutes: 10));
      await tester.tap(find.text(data.activity.title));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Editar actividad'));
      final reminder = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(reminder);
      await tester.tap(reminder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 minutos antes').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(
        find.textContaining('La hora del recordatorio ya pasó'),
        findsOneWidget,
      );
      expect(data.backend.permissionRequests, 0);
      expect(data.backend.scheduled, isEmpty);
      expect(
        (jsonDecode(data.prefs.getString(ActivityStore.storageKey)!) as List)
            .single['reminder_minutes'],
        0,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );

  Future<void> dictate(WidgetTester tester, String words) async {
    await tapVisible(tester, find.text('Dictar actividad'));
    // Exercise the sheet-to-form transcript boundary, without simulating audio.
    Navigator.of(tester.element(find.byType(VoicePanel))).pop(words);
    await tester.pumpAndSettle();
  }

  int? selectedReminder(WidgetTester tester) => tester
      .state<FormFieldState<int>>(find.byType(DropdownButtonFormField<int>))
      .value;

  testWidgets(
    'a full dictated command displays its reminder and schedules only after saving',
    (tester) async {
      final data = await local(tester);
      await tester.tap(find.text(data.activity.title));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Editar actividad'));
      await dictate(
        tester,
        'Crear tarea Avance final del curso IHM para mañana a las 23:59 prioridad alta y recuérdame una hora antes',
      );
      expect(selectedReminder(tester), 60);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Avance final',
      );
      expect(data.backend.scheduled, isEmpty);
      expect(data.backend.permissionRequests, 0);
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(data.backend.scheduled.length, 1);
      final scheduled = data.backend.scheduled.values.single;
      expect(scheduled.activity.reminderMinutes, 60);
      expect(scheduled.activity.title, 'Avance final');
      expect(scheduled.activity.course, courses.first);
      expect(scheduled.activity.priority, 'Alta');
      expect(
        scheduled.at,
        scheduled.activity.dueAt.subtract(const Duration(hours: 1)),
      );
      final row =
          (jsonDecode(data.prefs.getString(ActivityStore.storageKey)!) as List)
                  .single
              as Map;
      expect(row['reminder_minutes'], 60);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );

  testWidgets(
    'dictating only a reminder preserves the activity, omission preserves the reminder and explicit removal cancels it',
    (tester) async {
      final data = await local(tester);
      await tester.tap(find.text(data.activity.title));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Editar actividad'));
      final initialDate = tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Fecha de entrega *'),
          )
          .controller!
          .text;
      final initialTime = tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Hora de entrega *'),
          )
          .controller!
          .text;
      await dictate(tester, 'Por favor, recuérdame una hora antes.');
      expect(selectedReminder(tester), 60);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        data.activity.title,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Fecha de entrega *'),
            )
            .controller!
            .text,
        initialDate,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Hora de entrega *'),
            )
            .controller!
            .text,
        initialTime,
      );
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(data.backend.scheduled.values.single.activity.priority, 'Media');
      expect(data.backend.scheduled.values.single.activity.reminderMinutes, 60);
      await tapVisible(tester, find.text('Editar actividad'));
      await dictate(
        tester,
        'Crear tarea Cambio de nombre del curso IHM para mañana a las 23:59 prioridad alta',
      );
      expect(selectedReminder(tester), 60);
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(
        data.backend.scheduled.values.single.activity.title,
        'Cambio de nombre',
      );
      expect(data.backend.scheduled.values.single.activity.reminderMinutes, 60);
      await tapVisible(tester, find.text('Editar actividad'));
      await dictate(tester, 'Sin recordatorio');
      expect(selectedReminder(tester), 0);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Cambio de nombre',
      );
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(data.backend.scheduled, isEmpty);
      final row =
          (jsonDecode(data.prefs.getString(ActivityStore.storageKey)!) as List)
                  .single
              as Map;
      expect(row['reminder_minutes'], 0);
      expect(row['priority'], 'Alta');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );

  testWidgets(
    'an unsupported reminder blocks saving until the student selects an available option',
    (tester) async {
      final data = await local(tester);
      await tester.tap(find.text(data.activity.title));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Editar actividad'));
      await dictate(tester, 'Recuérdame 15 minutos antes');
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(
        find.text('Selecciona una opción para el recordatorio dictado.'),
        findsOneWidget,
      );
      expect(data.backend.permissionRequests, 0);
      expect(data.backend.scheduled, isEmpty);
      await dictate(
        tester,
        'Crear tarea Cambio de título del curso IHM para mañana a las 23:59',
      );
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(
        find.text('Selecciona una opción para el recordatorio dictado.'),
        findsOneWidget,
      );
      final reminder = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(reminder);
      await tester.tap(reminder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 minutos antes').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Guardar actividad'));
      expect(data.backend.scheduled.values.single.activity.reminderMinutes, 30);
      expect(data.backend.permissionRequests, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      data.service.dispose();
    },
  );
}
