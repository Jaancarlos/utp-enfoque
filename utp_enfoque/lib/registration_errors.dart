import 'package:supabase_flutter/supabase_flutter.dart';

String signInAuthMessage(AuthException error) => switch (error.code) {
  'invalid_credentials' =>
    'El correo o la contraseña no coinciden. Revisa ambos e inténtalo nuevamente.',
  'email_not_confirmed' =>
    'Confirma tu correo antes de iniciar sesión. Ingresa el código que recibiste.',
  'over_request_rate_limit' =>
    'Espera unos minutos antes de volver a iniciar sesión.',
  _ when (int.tryParse(error.statusCode ?? '') ?? 0) >= 500 =>
    'El servicio de acceso no está disponible en este momento. Inténtalo más tarde.',
  _ => 'No pudimos completar el acceso. Revisa tus datos e intenta nuevamente.',
};

String verificationAuthMessage(AuthException error) => switch (error.code) {
  'otp_expired' || 'otp_disabled' =>
    'El código es incorrecto o ha vencido. Revisa el último correo o solicita uno nuevo.',
  'over_request_rate_limit' =>
    'Demasiados intentos. Espera unos minutos antes de volver a verificar.',
  _ when (int.tryParse(error.statusCode ?? '') ?? 0) >= 500 =>
    'No pudimos verificar tu cuenta en este momento. Inténtalo más tarde.',
  _ => 'No pudimos verificar el código. Revísalo e inténtalo nuevamente.',
};

String registrationAuthMessage(AuthException error) {
  // Supabase uses unexpected_failure for SMTP failures and other server errors.
  // Only identify delivery failures when its public message names that step.
  if (error.message.toLowerCase().contains(
    'error sending confirmation email',
  )) {
    return 'No pudimos enviar el correo de confirmación. Vuelve a intentarlo más tarde.';
  }
  return switch (error.code) {
    'over_email_send_rate_limit' || 'over_request_rate_limit' =>
      'Espera unos minutos antes de solicitar otro correo.',
    'email_address_not_authorized' =>
      'No pudimos enviar la confirmación a esta dirección. Usa un correo habilitado para las pruebas.',
    'user_already_exists' || 'email_exists' =>
      'Ya existe una cuenta con este correo. Vuelve a iniciar sesión.',
    'weak_password' =>
      'La contraseña no cumple los requisitos. Elige una más segura.',
    _ when (int.tryParse(error.statusCode ?? '') ?? 0) >= 500 =>
      'El servicio de registro no está disponible en este momento. Inténtalo más tarde.',
    _ =>
      'No pudimos completar el registro. Revisa tus datos e intenta nuevamente.',
  };
}
