import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:utp_enfoque/registration_errors.dart';

void main() {
  test(
    'verification distinguishes invalid codes, throttling and service errors',
    () {
      expect(
        verificationAuthMessage(
          const AuthException('Invalid token', code: 'otp_expired'),
        ),
        contains('incorrecto o ha vencido'),
      );
      expect(
        verificationAuthMessage(
          const AuthException(
            'Too many requests',
            code: 'over_request_rate_limit',
          ),
        ),
        contains('Demasiados intentos'),
      );
      expect(
        verificationAuthMessage(
          const AuthException('Server error', statusCode: '500'),
        ),
        contains('Inténtalo más tarde'),
      );
    },
  );
  test('sign-in distinguishes wrong credentials from an unconfirmed email', () {
    final wrong = signInAuthMessage(
      const AuthApiException(
        'Invalid login credentials',
        code: 'invalid_credentials',
        statusCode: '400',
      ),
    );
    expect(wrong, contains('correo o la contraseña no coinciden'));
    expect(wrong, isNot(contains('Confirma')));
    final pending = signInAuthMessage(
      const AuthApiException(
        'Email not confirmed',
        code: 'email_not_confirmed',
        statusCode: '400',
      ),
    );
    expect(pending, contains('Confirma tu correo'));
    expect(pending, isNot(wrong));
  });
  test('SMTP failure names the confirmation email step', () {
    final message = registrationAuthMessage(
      const AuthApiException(
        'Error sending confirmation email',
        code: 'unexpected_failure',
        statusCode: '500',
      ),
    );
    expect(message, contains('correo de confirmación'));
    expect(message, isNot(contains('Revisa tus datos')));
  });

  test('an unrelated server failure does not blame student data or SMTP', () {
    final message = registrationAuthMessage(
      const AuthApiException(
        'Database error saving new user',
        code: 'unexpected_failure',
        statusCode: '500',
      ),
    );
    expect(message, contains('servicio de registro'));
    expect(message, isNot(contains('correo')));
    expect(message, isNot(contains('Revisa tus datos')));
  });

  test(
    'password and email-rate errors retain their specific recovery advice',
    () {
      expect(
        registrationAuthMessage(
          const AuthApiException(
            'Weak password',
            code: 'weak_password',
            statusCode: '422',
          ),
        ),
        contains('contraseña'),
      );
      expect(
        registrationAuthMessage(
          const AuthApiException(
            'Email rate limit exceeded',
            code: 'over_email_send_rate_limit',
            statusCode: '429',
          ),
        ),
        contains('Espera unos minutos'),
      );
    },
  );
}
