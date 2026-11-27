import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_store.dart';
import 'package:utp_enfoque/main.dart';
import 'package:utp_enfoque/voice_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('es_PE'));

  Future<SharedPreferences> prepare(
    WidgetTester tester,
    List<Activity> activities,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      ActivityStore.storageKey: jsonEncode(
        activities.map((a) => a.toJson()).toList(),
      ),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      EnfoqueApp(
        enableCoachmarks: false,
        manageAccountLifecycle: false,
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();
    return preferences;
  }

  testWidgets(
    'the normal detail entry completes an activity and undo restores it',
    (tester) async {
      final activity = Activity(
        id: Activity.newId(),
        title: 'Avance final',
        course: courses.first,
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime.now().add(const Duration(days: 2)),
      );
      final preferences = await prepare(tester, [activity]);
      await tester.tap(find.text('Avance final'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Marcar como completada'));
      await tester.tap(find.text('Marcar como completada'));
      await tester.pumpAndSettle();
      final rows =
          jsonDecode(preferences.getString(ActivityStore.storageKey)!) as List;
      expect(rows.single['completed'], isTrue);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      final restored =
          jsonDecode(preferences.getString(ActivityStore.storageKey)!) as List;
      expect(restored.single['completed'], isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dictation fills the course and preserves it when the next phrase omits it',
    (tester) async {
      await prepare(tester, []);
      await tester.tap(find.byTooltip('Agregar actividad'));
      await tester.pumpAndSettle();
      final cases = [
        (
          words:
              'Crear tarea Avance final de curso I. H. M. para el viernes a las 23:59 prioridad alta',
          course: courses.first,
        ),
        (
          words: 'Crear tarea Otra entrega para mañana a las 23:59',
          course: courses.first,
        ),
        (
          words:
              'Crear tarea Informe del curso Matemáticas para mañana a las 23:59',
          course: null,
        ),
      ];
      for (final example in cases) {
        await tester.ensureVisible(find.text('Dictar actividad'));
        await tester.tap(find.text('Dictar actividad'));
        await tester.pumpAndSettle();
        // Simulate the transcript returned by the voice sheet, not microphone audio.
        Navigator.of(
          tester.element(find.byType(VoicePanel)),
        ).pop(example.words);
        await tester.pumpAndSettle();
        final field = tester.widget<DropdownButtonFormField<String>>(
          find.byType(DropdownButtonFormField<String>),
        );
        expect(field.initialValue, example.course);
      }
      expect(
        find.textContaining('No pudimos identificar un único curso'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a student can create an activity through the real form', (
    tester,
  ) async {
    final preferences = await prepare(tester, []);
    await tester.tap(find.byTooltip('Agregar actividad'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Entrega de prueba',
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(courses.first).last);
    await tester.pumpAndSettle();
    final dateField = find.widgetWithText(TextFormField, 'Fecha de entrega *');
    await tester.ensureVisible(dateField);
    await tester.tap(dateField);
    await tester.pumpAndSettle();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(DatePickerDialog)),
    );
    if (tomorrow.month != DateTime.now().month) {
      await tester.tap(find.byTooltip(localizations.nextMonthTooltip));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${tomorrow.day}').last);
    await tester.tap(find.text(localizations.okButtonLabel));
    await tester.pumpAndSettle();
    final timeField = find.widgetWithText(TextFormField, 'Hora de entrega *');
    await tester.ensureVisible(timeField);
    await tester.tap(timeField);
    await tester.pumpAndSettle();
    final timeLabels = MaterialLocalizations.of(
      tester.element(find.byType(TimePickerDialog)),
    );
    await tester.tap(find.text(timeLabels.okButtonLabel));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar actividad'));
    await tester.tap(find.text('Guardar actividad'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega de prueba'), findsOneWidget);
    final saved =
        jsonDecode(preferences.getString(ActivityStore.storageKey)!) as List;
    expect(saved.single['title'], 'Entrega de prueba');
    expect(saved.single['course'], courses.first);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty form blocks saving and shows field errors', (
    tester,
  ) async {
    await prepare(tester, []);
    await tester.tap(find.byTooltip('Agregar actividad'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar actividad'));
    await tester.tap(find.text('Guardar actividad'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre de la actividad.'), findsOneWidget);
    expect(find.text('Selecciona el curso.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'accessibility preferences work at 200 percent on a narrow screen',
    (tester) async {
      final preferences = await prepare(tester, []);
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accesibilidad'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Texto más grande'));
      await tester.pumpAndSettle();
      expect(preferences.getBool('largeText'), isTrue);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('Adapta tu experiencia'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inicio'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
