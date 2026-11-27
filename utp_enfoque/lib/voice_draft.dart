import 'activity.dart';

const _courseAliases = <String, List<String>>{
  'Interacción Hombre Máquina': [
    'ihm',
    'i h m',
    'i hm',
    'i hache eme',
    'y h m',
    'y hm',
    'interaccion humano maquina',
    'interaccion hombre y maquina',
  ],
  'Bases de Datos Avanzadas': [
    'bases de datos',
    'base de datos',
    'base de datos avanzada',
    'bda',
    'b d a',
  ],
  'Diseño y Arquitectura de Software': [
    'diseno y arquitectura del software',
    'diseno de software',
    'arquitectura de software',
    'das',
    'd a s',
  ],
};

String normalizeSpanish(String value) {
  const accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };
  return value.toLowerCase().replaceAllMapped(
    RegExp('[áéíóúüñ]'),
    (match) => accents[match[0]]!,
  );
}

class VoiceDraft {
  const VoiceDraft({
    required this.title,
    this.course,
    this.courseMentioned = false,
    this.type,
    this.priority,
    this.date,
    this.hour,
    this.minute,
    this.reminderMinutes,
    this.reminderMentioned = false,
    this.reminderOnly = false,
  });

  final String title;
  final String? course;
  final bool courseMentioned;
  final String? type;
  final String? priority;
  final DateTime? date;
  final int? hour;
  final int? minute;
  final int? reminderMinutes;
  final bool reminderMentioned;
  final bool reminderOnly;
}

class _ReminderCommand {
  const _ReminderCommand(
    this.remaining, {
    this.minutes,
    this.mentioned = false,
    this.only = false,
  });
  final String remaining;
  final int? minutes;
  final bool mentioned;
  final bool only;
}

int? _spokenReminderMinutes(String duration) {
  final value = duration
      .trim()
      .replaceAll(RegExp(r'^[,;:\s]+|[,;:\s]+$'), '')
      .replaceFirst(RegExp(r'^(?:(?:de|con|para|a)\s+)+'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (value == 'media hora') return 30;
  final match = RegExp(
    r'^(\d+|un|una|uno|dos|treinta|sesenta|ciento veinte|veinticuatro)\s+(minutos?|min\.?|horas?|h|dias?)$',
  ).firstMatch(value);
  if (match == null) return null;
  const numbers = {
    'un': 1,
    'una': 1,
    'uno': 1,
    'dos': 2,
    'treinta': 30,
    'sesenta': 60,
    'ciento veinte': 120,
    'veinticuatro': 24,
  };
  final amount = int.tryParse(match[1]!) ?? numbers[match[1]!];
  if (amount == null) return null;
  final unit = match[2]!;
  final minutes =
      amount *
      (unit.startsWith('h')
          ? 60
          : unit.startsWith('dia')
          ? 1440
          : 1);
  return minutes > 0 && reminderOptions.containsKey(minutes) ? minutes : null;
}

_ReminderCommand _extractReminder(String transcript) {
  final text = normalizeSpanish(transcript);
  const noun = r'(?:recordatorios?|avisos?|notificacion(?:es)?)';
  const number =
      r'(?:\d+|una?|uno|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|cuarenta|sesenta|noventa|ciento|veinticuatro|media|medio)\b';
  final markers = RegExp(
    r'\b(?:y\s+)?(?:(?<off>sin\s+(?:ningun[ao]?\s+)?' +
        noun +
        r'|no\s+(?:me\s+)?(?:recuerdes|avises|notifiques)|no\s+(?:agregues|anadas|pongas|quiero)\s+(?:un\s+)?recordatorios?)' +
        r'|(?<on>recuerdame|avisame|notificame|recordarme|con\s+(?:un\s+)?recordatorio' +
        r'|(?:agrega(?:r)?|anade|anadir|pon|poner|cambia(?:r)?|modifica(?:r)?)\s+(?:un\s+|el\s+)?recordatorio' +
        r'|recordatorio(?=[\s,:]+(?:(?:de|para|a|con)\s+)?' +
        number +
        r')))\b',
  ).allMatches(text).toList();
  if (markers.isEmpty) return _ReminderCommand(transcript);
  final values = <int?>[];
  final spans = <({int start, int end})>[];
  var consumed = 0;
  for (var index = 0; index < markers.length; index++) {
    final marker = markers[index];
    if (marker.start < consumed) continue;
    final limit = index + 1 < markers.length
        ? markers[index + 1].start
        : text.length;
    var end = marker.end;
    int? minutes;
    if (marker.namedGroup('off') != null) {
      minutes = 0;
    } else {
      final rest = text.substring(marker.end, limit);
      final relative = RegExp(
        r'\b(?:antes(?:\s+de(?:l\s+vencimiento|\s+(?:la\s+)?(?:entrega|fecha\s+de\s+entrega|vencimiento)))?|de\s+anticipacion)\b',
      ).firstMatch(rest);
      if (relative == null) {
        // An incomplete reminder must not become the activity's date or time.
        end = limit;
      } else {
        minutes = _spokenReminderMinutes(rest.substring(0, relative.start));
        end = marker.end + relative.end;
        final tail = text.substring(end, limit);
        // Do not choose one duration from alternatives or an unknown reference.
        final alternative = RegExp(
          r'^\s*[,;]?\s*(?:y|o|mejor|mas bien)\s+' +
              number +
              r'.*?\b(?:antes|despues)\b',
        ).firstMatch(tail);
        if (alternative != null) {
          minutes = null;
          end += alternative.end;
        }
        if (RegExp(r'^\s+de(?:l)?\s+(?!curso\b)').hasMatch(tail)) {
          minutes = null;
          end = limit;
        }
      }
    }
    spans.add((start: marker.start, end: end));
    values.add(minutes);
    consumed = end;
  }
  var remaining = transcript;
  for (final span in spans.reversed) {
    remaining = remaining.replaceRange(span.start, span.end, ' ');
  }
  remaining = remaining
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,;]+|[\s,;]+$'), '')
      .trim();
  final only = normalizeSpanish(remaining)
      .replaceAll(
        RegExp(r'\b(?:por favor|mas bien|mejor|solo|solamente|y)\b'),
        '',
      )
      .replaceAll(RegExp(r'[\s,.;:¡!¿?]'), '')
      .isEmpty;
  final resolved = values.any((v) => v == null) || values.toSet().length != 1
      ? null
      : values.first;
  return _ReminderCommand(
    only ? '' : remaining,
    minutes: resolved,
    mentioned: true,
    only: only,
  );
}

/// Extracts only the supported, explicit command fields. The form requires review.
VoiceDraft parseVoiceDraft(String transcript, DateTime now) {
  final reminder = _extractReminder(transcript);
  final text = normalizeSpanish(reminder.remaining);
  final courseText = text
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final courseMarker = RegExp(r'\bcurso\b').firstMatch(courseText);
  final courseSearch = courseMarker == null
      ? courseText
      : courseText.substring(courseMarker.end);
  final matchedCourses = <String>[];
  for (final item in courses) {
    final names = [normalizeSpanish(item), ...?_courseAliases[item]];
    if (names.any(
      (name) => RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(courseSearch),
    )) {
      matchedCourses.add(item);
    }
  }
  final course = matchedCourses.length == 1 ? matchedCourses.single : null;
  String? type;
  for (final item in activityTypes) {
    if (text.contains(normalizeSpanish(item))) type = item;
  }
  if (RegExp(r'\bexamen\b').hasMatch(text)) type = 'Evaluación';
  String? priority;
  for (final item in priorities) {
    if (text.contains('prioridad ${normalizeSpanish(item)}')) priority = item;
  }

  DateTime? date;
  final today = DateTime(now.year, now.month, now.day);
  if (text.contains('pasado manana')) {
    date = DateTime(now.year, now.month, now.day + 2);
  } else if (RegExp(
    r'\bmanana\b',
  ).hasMatch(text.replaceAll('de la manana', ''))) {
    date = DateTime(now.year, now.month, now.day + 1);
  } else if (RegExp(r'\bhoy\b').hasMatch(text)) {
    date = today;
  }
  const days = [
    'lunes',
    'martes',
    'miercoles',
    'jueves',
    'viernes',
    'sabado',
    'domingo',
  ];
  for (var i = 0; i < days.length; i++) {
    if (!RegExp('\\b${days[i]}\\b').hasMatch(text)) continue;
    var delta = (i + 1 - now.weekday + 7) % 7;
    if (delta == 0 && text.contains('proximo')) delta = 7;
    date = DateTime(now.year, now.month, now.day + delta);
  }
  final numericDate = RegExp(
    r'\b(\d{1,2})/(\d{1,2})/(\d{4})\b',
  ).firstMatch(text);
  if (numericDate != null) {
    final day = int.parse(numericDate[1]!);
    final month = int.parse(numericDate[2]!);
    final year = int.parse(numericDate[3]!);
    final candidate = DateTime(year, month, day);
    date =
        candidate.year == year &&
            candidate.month == month &&
            candidate.day == day
        ? candidate
        : null;
  }

  int? hour;
  int? minute;
  final clock = RegExp(
    r'\ba las?\s+(\d{1,2})(?::(\d{2}))?\s*(p\.?\s*m\.?|a\.?\s*m\.?|de la (?:noche|tarde|manana))?',
  ).firstMatch(text);
  if (clock != null) {
    var h = int.parse(clock[1]!);
    final m = int.parse(clock[2] ?? '0');
    final suffix = clock[3] ?? '';
    final pm =
        suffix.startsWith('p') ||
        suffix.contains('noche') ||
        suffix.contains('tarde');
    final am = suffix.startsWith('a') || suffix.contains('manana');
    // A spoken 1–12 without a period is ambiguous. Leave the time for the user.
    if (m < 60 &&
        h < 24 &&
        ((h >= 1 && h <= 12 && (pm || am)) || h == 0 || h > 12)) {
      if (h == 12 && am) h = 0;
      if (h < 12 && pm) h += 12;
      hour = h;
      minute = m;
    }
  }

  final prefix = RegExp(
    r'^(?:por favor\s+)?(?:(?:crea|crear|registra|registrar|agrega|agregar)\s+)?(?:una?\s+)?(?:tarea|actividad|evaluaci[oó]n|lectura)?\s*',
    caseSensitive: false,
  );
  var title = reminder.remaining.replaceFirst(prefix, '').trim();
  final boundary = RegExp(
    r'\s+(?:para\s+(?:el\s+)?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|ma[nñ]ana|hoy|\d)|(?:el\s+)?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)|a las?\s+\d|prioridad\s+(?:alta|media|baja)|del?\s+curso\s+)',
    caseSensitive: false,
  ).firstMatch(title);
  if (boundary != null) title = title.substring(0, boundary.start).trim();
  if (reminder.mentioned) title = title.replaceAll(RegExp(r'[,;:\s]+$'), '');
  return VoiceDraft(
    title: title,
    course: course,
    courseMentioned: courseMarker != null || matchedCourses.isNotEmpty,
    type: type,
    priority: priority,
    date: date,
    hour: hour,
    minute: minute,
    reminderMinutes: reminder.minutes,
    reminderMentioned: reminder.mentioned,
    reminderOnly: reminder.only,
  );
}
