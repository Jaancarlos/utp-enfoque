import 'package:flutter_test/flutter_test.dart';
import 'package:utp_enfoque/voice_draft.dart';

void main() {
  final wednesday = DateTime(2026, 11, 18, 10);

  for (final entry in {
    'recuérdame media hora antes': 30,
    'con recordatorio de 30 minutos antes': 30,
    'recordatorio treinta minutos antes': 30,
    'recuérdame una hora antes': 60,
    'recuérdame, una hora antes': 60,
    'recordatorio: una hora antes': 60,
    'avísame 1 hora antes de la entrega': 60,
    'agregar un recordatorio sesenta minutos antes': 60,
    'añade un recordatorio de dos horas antes': 120,
    'con un recordatorio de 120 minutos de anticipación': 120,
    'recuérdame ciento veinte minutos antes': 120,
    'recuérdame un día antes del vencimiento': 1440,
    'recordatorio de 24 horas antes': 1440,
    'avísame veinticuatro horas antes': 1440,
  }.entries) {
    test(
      'extracts the supported reminder «${entry.key}» without changing the activity',
      () {
        final draft = parseVoiceDraft(
          'Crear tarea Avance final del curso IHM para el viernes a las 23:59 prioridad alta y ${entry.key}',
          wednesday,
        );
        expect(draft.reminderMentioned, isTrue);
        expect(draft.reminderMinutes, entry.value);
        expect(draft.reminderOnly, isFalse);
        expect(draft.title, 'Avance final');
        expect(draft.course, 'Interacción Hombre Máquina');
        expect(draft.date, DateTime(2026, 11, 20));
        expect(draft.hour, 23);
        expect(draft.minute, 59);
        expect(draft.priority, 'Alta');
      },
    );
  }

  test('recognizes explicit disabling and reminder-only commands', () {
    for (final phrase in [
      'sin recordatorio',
      'sin ningún recordatorio',
      'sin avisos',
      'no me avises',
      'no me recuerdes',
      'no agregues un recordatorio',
      'mejor sin recordatorio',
    ]) {
      final draft = parseVoiceDraft(phrase, wednesday);
      expect(draft.reminderMinutes, 0, reason: phrase);
      expect(draft.reminderMentioned, isTrue, reason: phrase);
      expect(draft.reminderOnly, isTrue, reason: phrase);
    }
    final only = parseVoiceDraft(
      'Por favor, recuérdame una hora antes.',
      wednesday,
    );
    expect(only.reminderMinutes, 60);
    expect(only.reminderOnly, isTrue);
    expect(only.title, isEmpty);
    expect(
      parseVoiceDraft(
        'Mejor recuérdame una hora antes',
        wednesday,
      ).reminderOnly,
      isTrue,
    );
  });

  test(
    'leaves an omitted reminder unchanged and literal titles are not reminder commands',
    () {
      for (final phrase in [
        'Crear tarea Investigar interfaces',
        'Crear tarea Diseñar un recordatorio del curso IHM para mañana a las 23:59',
        'Crear tarea Recordatorio de clase',
      ]) {
        final draft = parseVoiceDraft(phrase, wednesday);
        expect(draft.reminderMentioned, isFalse, reason: phrase);
        expect(draft.reminderMinutes, isNull, reason: phrase);
      }
      expect(
        parseVoiceDraft('Crear tarea Recordatorio de clase', wednesday).title,
        'Recordatorio de clase',
      );
    },
  );

  test('a reminder between fields does not leak into the title or deadline', () {
    final draft = parseVoiceDraft(
      'Crear tarea Avance final con recordatorio de un día antes, del curso IHM para mañana a las 23:59 prioridad alta',
      wednesday,
    );
    expect(draft.title, 'Avance final');
    expect(draft.course, 'Interacción Hombre Máquina');
    expect(draft.reminderMinutes, 1440);
    expect(draft.date, DateTime(2026, 11, 19));
    expect(draft.hour, 23);
  });

  test(
    'unsupported, incomplete and conflicting reminders require review instead of rounding',
    () {
      for (final phrase in [
        'recuérdame 15 minutos antes',
        'recordatorio quince minutos antes',
        'recuérdame una hora y media antes',
        'recuérdame 1.5 horas antes',
        'recuérdame 0 minutos antes',
        'recuérdame dos días antes',
        'agrega un recordatorio',
        'recuérdame mañana a las 8 de la mañana',
        'recuérdame una hora después',
        'recuérdame una hora antes de clase',
        'recuérdame treinta minutos o una hora antes',
        'recuérdame una hora antes y dos horas antes',
        'sin recordatorio y recuérdame una hora antes',
        'recuérdame una hora antes y recuérdame dos horas antes',
      ]) {
        final draft = parseVoiceDraft(
          'Crear tarea Avance final del curso IHM para el viernes a las 23:59, $phrase',
          wednesday,
        );
        expect(draft.reminderMentioned, isTrue, reason: phrase);
        expect(draft.reminderMinutes, isNull, reason: phrase);
        expect(draft.date, DateTime(2026, 11, 20), reason: phrase);
        expect(draft.hour, 23, reason: phrase);
        expect(draft.title, 'Avance final', reason: phrase);
      }
    },
  );

  test('recognizes the reported phrase with a line break', () {
    final draft = parseVoiceDraft(
      'Crear tarea Avance final de curso IHM para el\nviernes a las 23:59 prioridad alta',
      wednesday,
    );
    expect(draft.course, 'Interacción Hombre Máquina');
    expect(draft.courseMentioned, isTrue);
  });

  for (final alias in [
    'I H M',
    'I. H. M.',
    'I, H, M',
    'i hache eme',
    'y HM',
    'Interacción Humano Máquina',
    'Interacción Hombre-Máquina',
  ]) {
    test('recognizes the IHM transcription variant $alias', () {
      final draft = parseVoiceDraft(
        'Crear tarea Avance final del curso $alias para el viernes a las 23:59',
        wednesday,
      );
      expect(draft.course, 'Interacción Hombre Máquina');
    });
  }

  test('recognizes the other available courses by their short names', () {
    expect(
      parseVoiceDraft(
        'Crear tarea Informe del curso Bases de Datos',
        wednesday,
      ).course,
      'Bases de Datos Avanzadas',
    );
    expect(
      parseVoiceDraft(
        'Crear tarea Entrega del curso Arquitectura de Software',
        wednesday,
      ).course,
      'Diseño y Arquitectura de Software',
    );
  });

  test('prioritizes an explicit course over a course name in the title', () {
    final draft = parseVoiceDraft(
      'Crear tarea Revisar Bases de Datos del curso IHM',
      wednesday,
    );
    expect(draft.course, 'Interacción Hombre Máquina');
  });

  test('unknown and ambiguous courses require a manual selection', () {
    for (final text in [
      'Crear tarea Informe del curso Matemáticas',
      'Crear tarea Informe del curso IHM o Bases de Datos',
    ]) {
      final draft = parseVoiceDraft(text, wednesday);
      expect(draft.course, isNull);
      expect(draft.courseMentioned, isTrue);
    }
  });

  test('does not match an acronym embedded inside another word', () {
    final draft = parseVoiceDraft(
      'Crear tarea Revisar algoritmo ihmx',
      wednesday,
    );
    expect(draft.course, isNull);
    expect(draft.courseMentioned, isFalse);
  });

  test(
    'extracts a supported Spanish command using the actual reference date',
    () {
      final draft = parseVoiceDraft(
        'Crear tarea Avance final de curso IHM para el viernes a las 23:59 prioridad alta',
        wednesday,
      );
      expect(draft.title, 'Avance final');
      expect(draft.course, 'Interacción Hombre Máquina');
      expect(draft.date, DateTime(2026, 11, 20));
      expect(draft.hour, 23);
      expect(draft.minute, 59);
      expect(draft.priority, 'Alta');
    },
  );

  test('ambiguous twelve-hour time requires user review', () {
    final draft = parseVoiceDraft(
      'Entregar avance el viernes a las 8',
      wednesday,
    );
    expect(draft.hour, isNull);
    expect(draft.minute, isNull);
  });

  test('tomorrow morning is tomorrow and twelve am is midnight', () {
    final draft = parseVoiceDraft(
      'Crear tarea Entrega para mañana a las 12 a. m.',
      wednesday,
    );
    expect(draft.date, DateTime(2026, 11, 19));
    expect(draft.hour, 0);
    final morning = parseVoiceDraft(
      'Entrega para mañana a las 8 de la mañana',
      wednesday,
    );
    expect(morning.date, DateTime(2026, 11, 19));
    expect(morning.hour, 8);
  });

  test('rejects an impossible date and an invalid minute', () {
    final draft = parseVoiceDraft(
      'Entrega el 31/02/2027 a las 23:90',
      wednesday,
    );
    expect(draft.date, isNull);
    expect(draft.hour, isNull);
  });

  test(
    'leaves missing fields empty instead of inventing a course or deadline',
    () {
      final draft = parseVoiceDraft(
        'Crear tarea Investigar interfaces',
        wednesday,
      );
      expect(draft.title, 'Investigar interfaces');
      expect(draft.course, isNull);
      expect(draft.date, isNull);
      expect(draft.hour, isNull);
    },
  );
}
