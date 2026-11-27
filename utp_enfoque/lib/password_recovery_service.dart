import 'package:supabase_flutter/supabase_flutter.dart';

/// Recovery has its own in-memory session; it never signs into the app's store.
SupabaseClient createPasswordRecoveryClient() {
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isEmpty || key.isEmpty) {
    throw StateError('Falta la configuración de Supabase.');
  }
  return SupabaseClient(
    url,
    key,
    authOptions: AuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: _MemoryPkceStorage(),
    ),
  );
}

class _MemoryPkceStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
}

Future<void> clearRecoverySession(SupabaseClient client) async {
  try {
    await client.auth
        .signOut(scope: SignOutScope.local)
        .timeout(const Duration(seconds: 5));
  } catch (_) {
    // GoTrue clears local session state before attempting server revocation.
    // A failed revocation must not present a successful password change as failed.
    if (client.auth.currentSession != null) rethrow;
  }
}

String recoveryEmailMessage(AuthException error) => switch (error.code) {
  'over_email_send_rate_limit' || 'over_request_rate_limit' =>
    'Espera unos minutos antes de solicitar otro código.',
  _ => 'No pudimos enviar el código de recuperación. Inténtalo más tarde.',
};

String recoveryPasswordMessage(AuthException error) => switch (error.code) {
  'same_password' => 'Elige una contraseña diferente a la que usabas antes.',
  'weak_password' =>
    'La contraseña no cumple los requisitos. Elige una más segura.',
  'reauthentication_needed' || 'reauthentication_not_valid' =>
    'Solicita un nuevo código para volver a verificar tu cuenta.',
  'over_request_rate_limit' =>
    'Espera unos minutos antes de volver a actualizar tu contraseña.',
  _ => 'No pudimos actualizar tu contraseña. Inténtalo nuevamente.',
};
