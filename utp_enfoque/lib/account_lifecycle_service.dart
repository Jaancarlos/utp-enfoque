import 'package:supabase_flutter/supabase_flutter.dart';
import 'password_recovery_service.dart';

class AccountState {
  const AccountState(
    this.status, {
    this.requestId,
    this.requestedAt,
    this.deleteAfter,
    this.canCancel = true,
  });
  final String status;
  final String? requestId;
  final DateTime? requestedAt, deleteAfter;
  final bool canCancel;
  bool get active => status == 'active';
  factory AccountState.fromJson(dynamic raw) {
    if (raw is! Map ||
        ![
          'active',
          'deactivated',
          'pending_deletion',
          'deleted',
        ].contains(raw['status'])) {
      throw const AccountStateException(
        'No pudimos comprobar el estado de tu cuenta. Inténtalo nuevamente.',
      );
    }
    final requested = DateTime.tryParse(raw['requested_at']?.toString() ?? '');
    final deletion = DateTime.tryParse(raw['delete_after']?.toString() ?? '');
    if (raw['status'] == 'pending_deletion' &&
        (requested == null || deletion == null || raw['request_id'] == null)) {
      throw const AccountStateException(
        'No pudimos cargar tu solicitud. Inténtalo nuevamente.',
      );
    }
    return AccountState(
      raw['status'] as String,
      requestId: raw['request_id'] as String?,
      requestedAt: requested,
      deleteAfter: deletion,
      canCancel: raw['can_cancel'] != false,
    );
  }
}

class AccountStateException implements Exception {
  const AccountStateException(this.message);
  final String message;
}

/// The optional account-management API has not been deployed on this backend.
/// This is distinct from a rejected session, malformed state or network error.
class AccountBackendUnavailable implements Exception {
  const AccountBackendUnavailable();
}

class AccountLifecycleService {
  AccountLifecycleService({this.clientFactory = createPasswordRecoveryClient});
  final SupabaseClient Function() clientFactory;
  Future<AccountState> load(SupabaseClient client) async {
    try {
      return AccountState.fromJson(
        await client.rpc('get_account_state', params: const {}),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' &&
          error.message.contains('get_account_state')) {
        // A stale/missing RPC on an already migrated backend must stay blocked.
        // Probe only the table schema, requesting zero account rows.
        try {
          await client.from('account_lifecycle').select('user_id').limit(0);
        } on PostgrestException catch (schemaError) {
          if (schemaError.code == 'PGRST205' &&
              schemaError.message.contains('account_lifecycle')) {
            throw const AccountBackendUnavailable();
          }
          rethrow;
        }
      }
      rethrow;
    }
  }

  Future<AccountState> change(SupabaseClient client, String action) async {
    try {
      return AccountState.fromJson(
        await client.rpc('change_account_state', params: {'p_action': action}),
      );
    } on PostgrestException catch (e) {
      throw AccountStateException(
        e.code == '42501'
            ? 'Vuelve a iniciar sesión para verificar tu acceso.'
            : e.code == 'P0001'
            ? 'La solicitud cambió o terminó el plazo para cancelarla. Actualiza el estado de tu cuenta.'
            : 'No pudimos guardar la solicitud. Inténtalo nuevamente.',
      );
    }
  }

  Future<AccountState> passwordAction(
    SupabaseClient app,
    String action,
    String password,
  ) async {
    final owner = app.auth.currentUser;
    if (owner?.email == null) {
      throw const AccountStateException('Vuelve a iniciar sesión.');
    }
    final temporary = clientFactory();
    try {
      final response = await temporary.auth.signInWithPassword(
        email: owner!.email!,
        password: password,
      );
      if (response.session == null ||
          response.user?.id != owner.id ||
          app.auth.currentUser?.id != owner.id) {
        throw const AccountStateException(
          'La sesión cambió. Vuelve a iniciar sesión.',
        );
      }
      return await change(temporary, action);
    } on AuthException catch (e) {
      throw AccountStateException(
        e.code == 'invalid_credentials'
            ? 'La contraseña actual no es correcta.'
            : e.code == 'over_request_rate_limit'
            ? 'Espera unos minutos antes de volver a intentarlo.'
            : 'No pudimos verificar tu acceso. Revisa tu conexión.',
      );
    } finally {
      try {
        await clearRecoverySession(temporary);
      } catch (_) {
        /* In-memory client only. */
      }
      try {
        await temporary.dispose();
      } catch (_) {
        /* Keep confirmed server result. */
      }
    }
  }
}
