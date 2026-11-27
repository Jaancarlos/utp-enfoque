import 'dart:math';

const activityTypes = ['Tarea', 'Evaluación', 'Lectura'];
const priorities = ['Alta', 'Media', 'Baja'];
const courses = [
  'Interacción Hombre Máquina',
  'Bases de Datos Avanzadas',
  'Diseño y Arquitectura de Software',
];
const reminderOptions = <int, String>{
  0: 'Sin recordatorio',
  30: '30 minutos antes',
  60: '1 hora antes',
  120: '2 horas antes',
  1440: '1 día antes',
};

class Activity {
  const Activity({
    required this.id,
    required this.title,
    required this.course,
    required this.type,
    required this.priority,
    required this.dueAt,
    this.reminderMinutes = 0,
    this.description = '',
    this.completed = false,
  });

  final String id;
  final String title;
  final String course;
  final String type;
  final String priority;
  final DateTime dueAt;
  final int reminderMinutes;
  final String description;
  final bool completed;

  static String newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  factory Activity.fromJson(Map<String, dynamic> json) => Activity(
    id: json['id'] as String,
    title: json['title'] as String,
    course: json['course'] as String,
    type: json['type'] as String,
    priority: json['priority'] as String,
    dueAt: DateTime.parse(json['due_at'] as String).toLocal(),
    reminderMinutes: (json['reminder_minutes'] as num?)?.toInt() ?? 0,
    description: json['description'] as String? ?? '',
    completed: json['completed'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'course': course,
    'type': type,
    'priority': priority,
    'due_at': dueAt.toUtc().toIso8601String(),
    'reminder_minutes': reminderMinutes,
    'description': description,
    'completed': completed,
  };

  Activity withCompleted(bool value) => Activity(
    id: id,
    title: title,
    course: course,
    type: type,
    priority: priority,
    dueAt: dueAt,
    reminderMinutes: reminderMinutes,
    description: description,
    completed: value,
  );
}
