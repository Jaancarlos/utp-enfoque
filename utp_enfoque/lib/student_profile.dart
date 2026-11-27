import 'package:supabase_flutter/supabase_flutter.dart';

const campuses = [
  'Lima Centro',
  'Lima Norte',
  'Lima Sur',
  'Arequipa',
  'Trujillo',
];
const careers = [
  'Ingeniería de Sistemas',
  'Ingeniería Industrial',
  'Administración de Empresas',
  'Contabilidad',
  'Derecho',
];

class StudentProfile {
  const StudentProfile({
    required this.firstName,
    required this.lastName,
    required this.studentCode,
    required this.campus,
    required this.career,
    required this.termsAcceptedAt,
  });

  final String firstName;
  final String lastName;
  final String studentCode;
  final String campus;
  final String career;
  final DateTime termsAcceptedAt;

  String get fullName => '$firstName $lastName';

  Map<String, dynamic> toJson() => {
    'first_name': firstName.trim(),
    'last_name': lastName.trim(),
    'student_code': studentCode.trim().toUpperCase(),
    'campus': campus,
    'career': career,
    'terms_accepted_at': termsAcceptedAt.toUtc().toIso8601String(),
  };

  factory StudentProfile.fromJson(Map<String, dynamic> data) => StudentProfile(
    firstName: data['first_name'] as String,
    lastName: data['last_name'] as String,
    studentCode: data['student_code'] as String,
    campus: data['campus'] as String,
    career: data['career'] as String,
    termsAcceptedAt: DateTime.parse(data['terms_accepted_at'] as String),
  );

  static Future<StudentProfile?> load(SupabaseClient client) async {
    final id = _owner(client);
    final row = await client
        .from('student_profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (_owner(client) != id) throw const AuthException('La sesión cambió.');
    return row == null ? null : StudentProfile.fromJson(row);
  }

  Future<void> save(SupabaseClient client) async {
    final id = _owner(client);
    await client.from('student_profiles').upsert({'id': id, ...toJson()});
    if (_owner(client) != id) throw const AuthException('La sesión cambió.');
  }

  static String _owner(SupabaseClient client) {
    final id = client.auth.currentUser?.id;
    if (id == null) throw const AuthException('Vuelve a iniciar sesión.');
    return id;
  }
}

String? validateName(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Completa este campo.';
  if (text.length > 80) return 'Usa hasta 80 caracteres.';
  return null;
}

String? validateStudentCode(String? value) =>
    RegExp(r'^U\d{8}$').hasMatch((value ?? '').trim().toUpperCase())
    ? null
    : 'Usa U y 8 números. Ej. U20210842.';

String? validateEmail(String? value) =>
    value != null &&
        value.trim().length <= 254 &&
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
    ? null
    : 'Escribe un correo válido.';

List<bool> passwordRequirements(String password, String confirmation) => [
  password.length >= 8,
  RegExp(r'[A-ZÁÉÍÓÚÜÑ]').hasMatch(password),
  RegExp(r'\d').hasMatch(password),
  password.isNotEmpty && password == confirmation,
];
