# Historial de UTP Enfoque

## Incorporación al repositorio · 26 de noviembre de 2026

Se incorpora el estado existente del MVP **0.1.12+13**. Las versiones siguientes documentan trabajo realizado antes de iniciar este historial de Git. No representan tags ni commits históricos recuperados. Las fechas de los commits corresponden a su creación real.

## 0.1.12+13

- Icono Android propio con birrete, variantes adaptables y capa monocroma.
- Se verificaron el APK y la continuidad de su firma. No se modificó el código Dart respecto de 0.1.11.
- Se confirmó por consultas anónimas sin filas la existencia de los objetos del módulo de cuenta en Supabase; eso no verifica sus operaciones autenticadas ni la ejecución de Cron.

## 0.1.11+12

- Corrección del acceso ante un backend anterior sin el módulo de cuenta.
- Diferenciación de objetos ausentes, errores de permisos, sesión y conectividad.
- Análisis estático sin incidencias y 102 pruebas de Flutter aprobadas.

## 0.1.10+11

- Ajustes de perfil, accesibilidad y gestión de cuenta según Figma.
- Coachmarks para agregar, recordatorios y completar actividades.
- Aviso de actividad completada con Deshacer durante cuatro segundos; con navegación accesible permanece hasta una acción del usuario.
- Solicitud de eliminación con plazo de 30 días, cancelación y comprobante dentro de la app; desactivación y reactivación.

## 0.1.9

- Primera implementación de eliminación de cuenta, posteriormente sustituida por la solicitud diferida.
- Instrumentos iniciales de evaluación, reemplazados por el plan actualizado de 28 casos.

## 0.1.8

- Extracción de recordatorios desde el dictado.
- Revisión de instrucciones ambiguas y conservación de campos al dictar únicamente un recordatorio.

## 0.1.7

- Recordatorios locales Android, permisos y apertura de la actividad desde el aviso.
- Saludo con el primer nombre y selección correcta de las pestañas de navegación.
- Prueba nativa de programación y cancelación de avisos en emulador.

## 0.1.6

- Recuperación de contraseña por correo y código.

## 0.1.5

- Verificación de registro con código de seis dígitos.

## 0.1.3

- Registro de estudiante y perfil conectado a Supabase, adaptado al diseño de alta fidelidad.

## Base del MVP

- Flujos de acceso y organización académica en Flutter: actividades, entregas, progreso, dictado revisable y almacenamiento local.

