# UTP Enfoque

Organizador académico para Android, desarrollado con Flutter como proyecto final de Interacción Hombre Máquina del **Grupo 4**. Permite registrar actividades por formulario o dictado, organizar entregas, consultar el progreso y programar recordatorios.

**Versión del MVP: 0.1.12+13.** El repositorio incorpora el estado existente del proyecto; el historial de Git comienza con esta incorporación. La evolución anterior se describe en [CHANGELOG.md](CHANGELOG.md).

## Probar la aplicación

El APK de desarrollo está disponible en [Releases](https://github.com/Jaancarlos/utp-enfoque/releases/tag/v0.1.12). Descárgalo en Android y autoriza su instalación si el teléfono lo solicita. El APK conectado requiere una cuenta de prueba y conexión a internet para Supabase. No es una publicación en Google Play.

Para probar el código sin configurar servicios externos:

```sh
cd utp_enfoque
flutter pub get
flutter run
```

Sin configuración de Supabase la app utiliza **Modo local**. Ese modo permite probar las actividades y la interfaz, pero no demuestra el registro real ni la gestión de cuentas en la nube.

## Funcionalidades

- Registro de estudiante, confirmación de correo con código de seis dígitos, inicio y cierre de sesión y recuperación de contraseña.
- Creación, edición y eliminación de actividades; fechas, curso, prioridad y recordatorios.
- Dictado en español con revisión del formulario antes de guardar.
- Entregas, progreso y finalización con opción Deshacer.
- Perfil, coachmarks, texto ampliado, alto contraste y reducción de movimiento.
- Desactivación y reactivación; solicitud de eliminación con plazo de cancelación de 30 días cuando el backend está habilitado.
- Estados de carga, vacío, error y falta de conexión.

La voz usa el reconocedor del dispositivo y reglas de extracción de texto. No utiliza un modelo de lenguaje ni un agente autónomo.

## Entorno de desarrollo

- Flutter **3.41.9**, Dart **3.11.5** (entorno usado para el MVP).
- Android SDK y un dispositivo o emulador para ejecutar Android.
- JDK 17 para la compilación Android.
- Supabase opcional para autenticación y datos en la nube.

Las dependencias exactas se conservan en `utp_enfoque/pubspec.lock`. Los recursos y las licencias de las fuentes están en `utp_enfoque/assets`.

## Configuración de Supabase

```powershell
cd utp_enfoque
Copy-Item config.example.json config.json
# Completar localmente SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY.
flutter run --dart-define-from-file=config.json
```

`config.json` está excluido de Git. No colocar claves `service_role`, contraseñas SMTP ni credenciales de base de datos en la aplicación. Las políticas por propietario se aplican en el servidor.

Las migraciones, pruebas SQL y plantillas de correo están en `utp_enfoque/supabase`. Las migraciones describen la instalación de un proyecto nuevo y deben revisarse antes de ejecutarlas: el módulo de cuenta incluye funciones privilegiadas y borrado diferido. No repetirlas sobre el proyecto del equipo ya configurado. La configuración de correo y los flujos completos se detallan en [la documentación técnica](utp_enfoque/README.md).

## Verificar y compilar

```sh
cd utp_enfoque
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --dart-define-from-file=config.json
```

Para una compilación local sin nube, omitir `--dart-define-from-file=config.json`. El APK se genera en `utp_enfoque/build/app/outputs/flutter-apk/app-debug.apk`. Es una compilación de desarrollo; todavía no se ha configurado una firma de distribución para Google Play.

La prueba nativa de recordatorios requiere un dispositivo Android aislado de pruebas:

```sh
flutter test integration_test/reminders_android_test.dart -d <id-android>
```

## Estado de validación

Al preparar este repositorio se volvió a verificar el código 0.1.12 desde una copia limpia: análisis estático sin incidencias y **102 pruebas de Flutter aprobadas**. Las dependencias se resolvieron desde la caché local. El APK y su firma ya se habían verificado. Estas comprobaciones no sustituyen una evaluación con estudiantes ni las pruebas del recorrido completo en el teléfono de exposición.

Las pruebas de usabilidad aún no tienen resultados registrados. Deben comprobarse en Android dictado, permisos, avisos con la app cerrada y el ciclo de cuenta. Los textos de términos y privacidad requieren revisión del equipo. Los detalles y las fichas estarán en [la guía de entrega](docs/ENTREGA.md).

## Diseño y colaboración

Prototipo de referencia: [UTP Enfoque en Figma](https://www.figma.com/design/2Oe4h1tqt0HOvyFMbmEJYG/UTP-Enfoque---G4?node-id=1-2).

Consulta [CONTRIBUTING.md](CONTRIBUTING.md) para trabajar con ramas, commits y pull requests. Cada colaborador debe registrar sus propios cambios con su identidad; la incorporación inicial no atribuye retrospectivamente commits individuales al equipo.

