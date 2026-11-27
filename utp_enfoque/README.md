# UTP Enfoque · Primera versión Flutter

Aplicación Android basada en los flujos de alta fidelidad del proyecto de IHM.
Incluye actividades con guardado local, edición, filtros, próximas entregas,
finalización con opción de deshacer y preferencias de accesibilidad.

La versión 0.1.12+13 añade el icono propio de UTP Enfoque en Android: birrete
blanco sobre fondo rojo, reutilizando el vector del logo. Conserva la revisión
de Figma y la corrección de acceso de 0.1.11. El usuario activó el módulo de
gestión de cuenta en Supabase; se confirmó la existencia de su función y tabla
con consultas anónimas sin filas. Sus flujos reales en Android aún deben probarse.

## Ejecutar en Android

Abre esta carpeta en Visual Studio Code con las extensiones Flutter y Dart.
Conecta el celular por USB, habilita la depuración USB en las opciones de
desarrollador y acepta el aviso de autorización en el teléfono.

```powershell
flutter pub get
flutter devices
flutter run
```

El APK de prueba se genera con `flutter build apk --debug` y queda en
`build/app/outputs/flutter-apk/app-debug.apk`. Es una compilación de desarrollo.

## Registro por voz

Desde el botón + abre Nueva actividad y selecciona Dictar actividad.
Pulsa Empezar dictado, autoriza el micrófono, dicta una instrucción y pulsa
Terminar dictado. Selecciona Revisar datos, corrige el formulario y guarda.

Una instrucción compatible es «Crear tarea Avance final de curso IHM para el
viernes a las 23:59 prioridad alta y recuérdame una hora antes». El sistema interpreta hoy, mañana, pasado
mañana, los días de la semana y fechas escritas como dd/mm/aaaa. Usa la fecha
actual del teléfono. Una hora de 1 a 12 requiere indicar mañana, tarde, noche,
a. m. o p. m. para poder completarse automáticamente.

La voz usa el servicio de reconocimiento del dispositivo mediante
speech_to_text. Puede necesitar internet y el idioma español habilitado.
La extracción de campos usa reglas de texto y requiere revisión del estudiante.
Esta etapa funciona sin una cuenta de API de IA. El equipo ya probó el dictado
en Android; las frases añadidas en 0.1.8 quedan disponibles para su comprobación
con el reconocedor de voz del teléfono.

## Recordatorios por dictado · versión 0.1.8

El dictado reconoce «recuérdame media hora antes», «una hora antes», «dos horas
antes» y «un día antes», también con números, «avísame» o «con recordatorio».
«Sin recordatorio» y «no me avises» seleccionan Sin recordatorio. Si la instrucción
no menciona un recordatorio, conserva el que ya se eligió. Si únicamente se dicta
el recordatorio, conserva el título, curso, tipo, prioridad, fecha y hora actuales.

El formulario muestra el valor interpretado para que el estudiante lo revise.
La notificación se programa únicamente al guardar. El recordatorio se elimina
de la frase antes de extraer el título y la entrega, de modo que una fecha u hora
del propio aviso no se convierta en el vencimiento de la actividad.

Las duraciones no disponibles (por ejemplo, 15 o 90 minutos), las frases
incompletas o las opciones contradictorias requieren seleccionar una alternativa
en el formulario antes de guardar. No se redondean a otra anticipación. Se
mantienen las validaciones de fecha futura y permisos de notificación de 0.1.7.

## Guardado y recordatorios

Al ejecutar sin configuración de Supabase, el inicio indica Modo local.
Las actividades y preferencias se guardan con shared_preferences en el
dispositivo. Son datos de prueba y se pierden si se borra el almacenamiento
de la aplicación. Desde 0.1.7, Android programa una notificación local antes de
la entrega, según la anticipación elegida. No necesita un servicio de correo
para entregar estos recordatorios.

## Recordatorios e inicio · versión 0.1.7

La app solicita permiso para notificaciones y para alarmas exactas al guardar
una actividad con recordatorio. En Perfil > Recordatorios se puede revisar y
volver a solicitar los permisos. Si no se permiten notificaciones, la actividad
se guarda y se informa que el aviso no está activado. Si solo falta el permiso
de alarmas exactas, el aviso usa la programación aproximada de Android y se
indica que puede retrasarse.

Cada aviso muestra el título, curso y vencimiento. Al tocarlo se abre el detalle
de la actividad después de cargar los datos de la cuenta. Los avisos de otra
cuenta o de actividades eliminadas no abren información ajena. Al editar se
actualiza la programación, al completar o eliminar se cancela y Deshacer vuelve
a programar el aviso si su hora sigue siendo futura. Cerrar o cambiar de cuenta
cancela los avisos de la cuenta anterior. El acceso a Eliminar actividad está
en su detalle y solicita confirmación.

Las notificaciones se programan con flutter_local_notifications 21.0.0, compatible
con el SDK instalado. Se usa el instante UTC de la entrega, descontando la
anticipación; se incluyen los receptores de reinicio y actualización del paquete.
Las asignaciones de identificadores se conservan en el dispositivo. Al abrir o
volver a la app se concilian con las actividades cargadas. Si no se puede cargar
la nube al abrir, se conservan las alarmas anteriores de la misma cuenta. Una
edición hecha desde otro dispositivo se refleja al volver a cargar sus datos.

El formulario rechaza recordatorios cuya hora ya pasó. Las entregas completadas,
vencidas o sin recordatorio no generan avisos pendientes. La emisión final también
depende de que Android mantenga los permisos y permita las alarmas de la app.

El saludo usa el primer nombre del perfil, con los metadatos de registro como
alternativa si no se puede cargar el perfil. Se actualiza después de editar los
datos. Los iconos y etiquetas de la barra inferior cambian con la pestaña activa;
Inicio deja de verse rojo al abrir Entregas, Progreso o Perfil.

Para comprobarlo en el teléfono, crea una entrega para dentro de 31 minutos y
selecciona «30 minutos antes». Permite las notificaciones y los avisos puntuales;
el aviso se programa para aproximadamente un minuto después de guardar. Déjala
pendiente y toca la notificación para comprobar el detalle. También puedes editar
la hora o completar la actividad antes del aviso para comprobar su cancelación.

Se ejecutó integration_test/reminders_android_test.dart en un emulador Android
API 37, con una instalación de prueba sin Supabase ni datos de cuentas reales:
se programó un aviso nativo, se comprobó su entrega mediante getActiveNotifications
y se confirmó su cancelación al completar la actividad. La prueba pasó.

## Conexión opcional con Supabase

1. Crea el proyecto y ejecuta las migraciones de supabase/migrations en orden,
   una sola vez, en el editor SQL.
2. Copia config.example.json a config.json.
3. Completa SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY con los datos públicos del proyecto.
4. Ejecuta `flutter run --dart-define-from-file=config.json`.
5. En Authentication > URL Configuration agrega
   `pe.edu.utp.enfoque://login-callback/` a Redirect URLs para conservar la
   compatibilidad con los enlaces enviados por versiones anteriores.
6. En Authentication > Sign In / Providers > Email configura Email OTP length
   en 6 y Email OTP expiration en 600 segundos. Mantén Confirm email habilitado.
7. Con SMTP personalizado activo, guarda supabase/templates/confirmation.html
   como plantilla Confirm sign up. Debe mostrar `{{ .Token }}`.

Con esa configuración aparecen el registro y el inicio de sesión reales.
Las actividades se guardan en Supabase con políticas por usuario. El guardado
local y el de Supabase usan espacios distintos. Los datos locales se conservan
en el teléfono y la migración de esos datos queda pendiente.

La configuración admite exclusivamente la clave pública publishable. Guarda
las claves administrativas y las de futuros servicios de IA en el servidor.
config.json está excluido de Git. Para generar el APK conectado usa
`flutter build apk --debug --dart-define-from-file=config.json`.

El proyecto `utp-enfoque` ya tiene aplicada la migración de actividades y el
retorno a Android. Se verificó en PostgreSQL que dos usuarios solo leen sus
propias actividades, que una actualización ajena no afecta filas y que una
inserción con otro propietario se rechaza. La transacción de prueba se revirtió.
La API REST también respondió HTTP 401 a una consulta sin sesión.

El registro por correo y la confirmación están habilitados. El 20/11/2026 se
comprobó que SMTP personalizado está activo con smtp.gmail.com, puerto 465 y
remitente UTP Enfoque. La contraseña de aplicación fue guardada por el usuario
directamente en Supabase; no se guarda en el código ni en el APK.
El usuario confirmó la recepción y el registro con el enlace anterior, después
de corregir el usuario SMTP a la dirección Gmail del remitente. La contraseña
de aplicación no se leyó ni se reemplazó.

## Recuperación de contraseña · versión 0.1.6

Desde el acceso, «¿Olvidaste tu contraseña?» abre el flujo 4 de Figma:
correo institucional, código de seis dígitos, nueva contraseña y confirmación.
Reutiliza los componentes del registro y los iconos originales de las pantallas
493:2566, 493:2568, 493:2570, 493:2571 y 493:2572. Figma no se modificó.

La solicitud y el reenvío llaman a auth.resetPasswordForEmail. La respuesta
visible es condicional para no revelar si existe una cuenta. Hay sesenta segundos
entre envíos al mismo correo. La verificación usa auth.verifyOTP con tipo recovery;
se rechaza una sesión de otro correo. Solo después de verificar se habilita el
cambio mediante auth.updateUser y los mismos requisitos del registro.

La recuperación usa un cliente Supabase independiente con sesión y almacenamiento
PKCE en memoria. La sesión temporal no se guarda ni abre Inicio. Al actualizar
la contraseña o cancelar se limpia y se descarta el cliente. Si la app se cierra
durante el proceso, debe solicitarse otro código. La sesión de recuperación no
se restaura como un acceso normal. No se cambia ni elimina el perfil o actividades.

La plantilla supabase/templates/recovery.html se guardó en Authentication >
Emails > Reset password con el asunto «Recupera tu acceso a UTP Enfoque».
Utiliza la variable Token y el vencimiento de diez minutos configurado para email.
La anterior se conserva en recovery.original.html. La evidencia del panel está
en evidence/correo-recuperacion-configurado.jpg; la vista previa muestra Token
sin sustituir. Supabase lo reemplaza por el código al enviar el correo.

Las pruebas con Auth simulado comprueban el recorrido completo, código inválido,
reenvío y espera, fallos de correo/actualización, contraseña repetida, sesión
ausente o de otro correo, cancelación, acceso posterior y texto al 200 % con teclado.
El usuario confirmó el correo y el cambio real en Android con el APK 0.1.6.

## Verificación por código · versión 0.1.5

Se guardó la plantilla de supabase/templates/confirmation.html con el asunto
«Confirma tu cuenta de UTP Enfoque» y la variable `{{ .Token }}`. El proyecto real
está configurado para seis dígitos y una vigencia de diez minutos. La plantilla
original está en supabase/templates/confirmation.original.html.

El registro conserva el correo y la contraseña. Tras crear la cuenta, se ingresa
el código en seis casillas que comparten un campo nativo: admite teclado numérico,
pegado, filtrado de caracteres y sugerencias de autocompletado del sistema.
La app llama a auth.verifyOTP con email, token y OtpType.email. Solo presenta
la confirmación cuando recibe una sesión del mismo correo ya verificado.
El estudiante puede leer el correo desde la PC e ingresar el código en Android.

El botón Verificar cuenta requiere seis dígitos completos. Se muestran errores
de código incorrecto o vencido, exceso de intentos, conexión y servicio. El
reenvío tiene una espera de sesenta segundos y utiliza auth.resend de tipo signup.
Si se cierra la app antes de verificar, iniciar sesión con una cuenta pendiente
de confirmación vuelve a abrir la pantalla del código y permite solicitar otro.
La pantalla de éxito vuelve al acceso, según el flujo del prototipo.

Usa el APK 0.1.5 o posterior para el registro por código: las versiones anteriores
esperan un enlace en el correo. Las cuentas ya confirmadas siguen entrando con
su contraseña y no necesitan repetir la verificación. El usuario confirmó la
recepción e ingreso correctos del código de registro en Android con 0.1.5.
El usuario confirmó el 20/11/2026 la prueba del recorrido completo en Android:
perfil, actividad por dictado y conservación de datos al cerrar y volver a iniciar
sesión. La siguiente prueba debe usar otro correo para comprobar el SMTP de Gmail.

## Registro del alumno · versión 0.1.3

El botón Crear una cuenta abre el flujo de Figma: datos personales con selectores
de sede y carrera, consentimiento, contraseña con confirmación y requisitos,
verificación de correo y cuenta verificada. Se conservaron los colores, fuentes,
espaciados e iconos originales; las letras se renderizan como texto.

La verificación actual utiliza el código de seis dígitos de la versión 0.1.5.
La pantalla solo muestra éxito cuando Supabase confirma el correo de esta solicitud.
No acepta como confirmación una sesión de otro correo.

Los datos de nuevas cuentas se envían como metadatos de registro. Un trigger
crea el perfil en public.student_profiles en la misma transacción del alta de
auth.users. Las contraseñas se gestionan exclusivamente mediante Supabase Auth.
Las cuentas anteriores pueden completar sus datos desde Mi perfil > Completar
mis datos, sin crear otra cuenta. Los perfiles existentes se pueden editar allí.
La consulta y escritura del perfil están restringidas al propietario con RLS.

La migración 202611200001_student_profiles.sql ya se aplicó al proyecto conectado.
supabase/tests/student_profiles_rls.sql verifica el trigger, el aislamiento entre
usuarios y la carga de perfiles de cuentas anteriores; revierte todos sus datos
de prueba. Se ejecutó correctamente en el proyecto real.

El texto de términos y privacidad conserva el aviso del prototipo: pendiente de
validación por el equipo. Las opciones de sede y carrera corresponden a las
listas del diseño. El validador permite correos de prueba mientras se configura
el envío institucional.

## Eliminación de cuenta y evaluación · versión 0.1.9 (histórico)

Perfil > Eliminar cuenta abre una advertencia, identifica el correo y solicita
la contraseña actual, aceptación de la pérdida de datos y confirmación final.
Cancelar conserva la cuenta. Mientras espera la respuesta se bloquean el regreso
y los envíos repetidos. Los errores no revelan detalles internos del servidor.

La contraseña se verifica mediante Supabase Auth en un cliente independiente con
sesión exclusivamente en memoria. La RPC delete_own_account no recibe un ID:
obtiene el propietario del JWT firmado y exige una sesión vigente creada en los
últimos cinco minutos y un método password reciente en AMR. Rechaza recuperación,
sesiones antiguas y una sesión de otro propietario. SECURITY DEFINER tiene
search_path vacío y permiso de ejecución únicamente para authenticated.
No se incluye ninguna clave administrativa en Flutter.

La migración 202611220001_delete_own_account.sql se aplicó al proyecto real.
La eliminación de auth.users borra perfil, actividades y sesiones por sus claves
foráneas. En el dispositivo se cancelan los avisos y se borran sus identificadores;
la sesión principal se limpia y vuelve al acceso. El modo local es independiente
y no muestra esta opción. Los avisos instalados en otros dispositivos no reciben
una cancelación remota; se concilian al recuperar la sesión y cargar la app.
El producto no ofrece recuperación tras confirmar el borrado. Los respaldos
administrados por el proveedor tienen su propio ciclo de retención.

supabase/tests/delete_own_account.sql se ejecutó correctamente en el backend:
verifica permisos, rechazo de sesiones antiguas/de recuperación/ajenas, borrado
en cascada y conservación de la segunda cuenta. Todos sus usuarios ficticios
y cambios se revirtieron con rollback; no se eliminaron cuentas reales.

Validación: suite completa con 85 pruebas aprobadas; tras ajustar la limpieza de
identificadores se repitieron las 14 pruebas de eliminación y recordatorios,
todas aprobadas. flutter analyze --no-pub sin incidencias. APK debug 0.1.9+10
conectado a Supabase compilado. Las pantallas de eliminación se probaron con
respuestas simuladas, texto al 200 % y teclado. La eliminación real desde el
teléfono debe probarse con una cuenta desechable; no se ha ejecutado esa prueba.

En entrega/evaluacion están el plan de 22 casos funcionales y el protocolo de
cinco tareas, junto con la ficha editable para duplicar por participante.
Se proponen de 3 a 5 estudiantes, sesiones de 15 a 20 minutos, registro de tiempos,
errores, ayuda y facilidad. Los resultados están vacíos: todavía no se han
realizado sesiones de usabilidad. La prueba de micrófono físico de los nuevos
comandos de recordatorio también permanece pendiente de registrar.

## Revisión de Figma · candidata 0.1.10+11

Se compararon los nodos de perfil 493:2574, accesibilidad 511:2602–2617,
cuenta 516:2650–2668, coachmarks 477:4051/4053 y 489:2597, y los estados
de inicio 489:2599, 510:2587/2682/2777 del archivo 2Oe4h1tqt0HOvyFMbmEJYG.
Las capturas de la aplicación están en evidence/figma-*.png. Se reutilizan los
SVG originales y las fuentes locales; las letras del logo siguen siendo texto.

El perfil conserva las agrupaciones, tarjetas, iconos, colores y jerarquía
de Figma y utiliza los datos reales del estudiante. Datos académicos permite
editar el perfil; Cuenta institucional abre desactivación y eliminación.
Se mantiene el nombre Entregas de la navegación existente de la aplicación.
Modo Enfoque ofrece un temporizador local de 25/5 minutos, sin aviso de sistema.

Los tres coachmarks resaltan agregar, configurar recordatorio y completar.
Se muestran una vez por cuenta en cada dispositivo; tienen Entendido y cierre
manual y se pueden repetir en Perfil > Ayuda y soporte. Esperan a que el destino
esté visible y la navegación haya terminado para medir el resaltado.

Actividad completada vuelve al inicio y muestra temporalmente la tarjeta verde,
Deshacer y cierre manual. El aviso dura cuatro segundos con persist:false.
Con navegación accesible del sistema permanece hasta una acción del usuario,
para facilitar el uso del lector de pantalla. Se verifican ambos comportamientos.
Se incluyen carga con cancelación, respuesta tardía descartada, vacío, error
con reintento y guardado sin conexión que conserva el formulario y el mismo ID.

Accesibilidad tiene los ocho estados de las tres preferencias, vista previa,
restablecimiento, persistencia y errores de escritura. El texto ampliado se ve
al 200 % en la vista previa y el contenido; la pantalla de ajustes mantiene la
escala del sistema como el diseño. Se respeta también el tamaño del sistema.
Alto contraste usa blanco y tinta, bordes reforzados e indicadores con texto.

La eliminación nueva tiene advertencia, escritura de ELIMINAR, verificación de
contraseña, solicitud programada, comprobante en la app, cancelación y resultado.
La desactivación conserva los datos y permite reactivar. Los estados de carga,
error, confirmación incompleta/completa, teclado y texto ampliado están cubiertos.
Las fechas provienen del servidor y se presentan en hora de Lima. Al vencer el
plazo, la interfaz bloquea la cancelación según el servidor; solo muestra Cuenta
eliminada tras una respuesta del backend que confirme el borrado.

El comprobante se consulta y copia dentro de la app. Esta versión no envía un
correo adicional de eliminación; el diseño del comprobante se adapta para
describir lo que realmente está disponible.

### Activación de Supabase (estado histórico al preparar 0.1.10)

Validación de la candidata: flutter analyze --no-pub sin incidencias, suite
completa de 94 pruebas aprobadas y APK debug 0.1.10+11 compilado con firma v2
verificada. El archivo es build/app/outputs/flutter-apk/utp-enfoque-0.1.10.apk
(156678288 bytes, SHA256 4DC459D9513581E1EAC86A688C33ED06837744944E21EFD585B519BA7404BA62).

Al preparar 0.1.10, supabase/migrations/202611220002_account_lifecycle.sql NO
se había aplicado al proyecto real. La revisión automática rechazó su ejecución
por requerir autorización específica para funciones privilegiadas, restricciones
RLS y borrado diferido. Se debe obtener esa aprobación antes de la activación.

La migración registra solicitudes del propietario autenticado, exige contraseña
reciente para solicitar eliminación o desactivar, limita el acceso a actividades
de cuentas pausadas y permite cancelar durante 30 días. Sustituye el borrado
inmediato de 0.1.9 por el nuevo flujo. pg_cron revisa cada 15 minutos las solicitudes
vencidas y elimina únicamente las que continúan pendientes, con cascada al perfil,
las actividades y las sesiones. El periodo se calcula en el servidor y una
cancelación compite bajo el mismo bloqueo que la finalización.

supabase/tests/account_lifecycle.sql pasó en PostgreSQL 17 local aislado con
usuarios ficticios y rollback: permisos, sesión antigua rechazada, pausa y
reactivación sin pérdida, aislamiento, 30 días exactos, idempotencia, cancelación,
rechazo de cancelación tardía y finalización sin afectar al segundo usuario.
La instancia local se detuvo al terminar. El registro pg_cron no se ejecutó
localmente ni en producción: depende de la activación pendiente en Supabase.

La evidencia SQL y las pruebas de interfaz usan datos ficticios. La candidata
todavía requiere una prueba física del flujo nuevo con una cuenta desechable
después de activar el backend. Los Word de evaluación documentan 0.1.9:
sus casos de eliminación inmediata deben reemplazarse por la secuencia de
solicitud, cancelación y desactivación de esta versión antes de usarlos.

## Corrección de acceso · versión 0.1.11+12

Validación: flutter analyze --no-pub sin incidencias y suite completa de
102 pruebas aprobadas. Las ocho pruebas nuevas cubren el backend anterior,
los errores de sesión/permisos, el esquema parcialmente disponible y la
conservación del bloqueo de cuentas pausadas o pendientes de eliminación.
APK conectado compilado en build/app/outputs/flutter-apk/utp-enfoque-0.1.11.apk,
con versión 0.1.11+12 y firma v2 verificada. Su certificado coincide con 0.1.10
para permitir instalarlo como actualización. Tamaño 156679524 bytes, SHA256
8578679E7AC6514744ECE4FD770559A807B9D0C05AC52313D3A9BFCE9F229E20.
La actualización en un teléfono físico queda pendiente de comprobar.

El APK 0.1.10 mostraba un error genérico de conexión al consultar una RPC que
todavía no se había desplegado. Se comprobó el backend real con consultas de
solo lectura: get_account_state devolvió 404/PGRST202 y account_lifecycle con
limit=0 devolvió 404/PGRST205. No se modificó Supabase ni se leyeron filas de cuenta.

AccountLifecycleService diferencia la ausencia del módulo de los errores de red,
sesión, permisos y respuestas inválidas. Solo admite compatibilidad con el
backend anterior cuando faltan tanto la RPC como la tabla del módulo. Si la
tabla existe, su consulta está denegada o hay cualquier otro error, conserva
el bloqueo. Una cuenta ya identificada como desactivada o pendiente de eliminar
tampoco puede pasar a compatibilidad si falla posteriormente la API.

En compatibilidad se conservan Supabase Auth, las consultas por propietario y
RLS del servidor. El inicio, actividades, perfil, accesibilidad, coachmarks y
aviso de cuatro segundos siguen disponibles. Cuenta institucional conserva su
diseño, muestra Gestión de cuenta en preparación y deshabilita desactivación y
eliminación. No llama al borrado inmediato antiguo ni simula solicitudes nuevas.
Si se activa el módulo posteriormente, la app vuelve a consultar al regresar
al primer plano y aplica el estado real de la cuenta.

Al validar 0.1.11, la migración 202611220002_account_lifecycle.sql seguía sin
aplicarse y pendiente de la autorización descrita arriba. La actualización puede
instalarse sobre la versión anterior; no requiere borrar el almacenamiento.

## Icono Android y estado del backend · versión 0.1.12+13

APK debug compilado: build/app/outputs/flutter-apk/utp-enfoque-0.1.12.apk,
156750018 bytes, SHA256 5814207EAF93271F2DCECD70F2936F3ED1C66434F057E0C23284C26E81DEC84F.
Versión del paquete 0.1.12+13 y firma v2 verificadas; mismo certificado que
0.1.11 para instalar como actualización. Dimensiones, color y presencia del
birrete en los diez PNG y XML adaptables verificados. La revisión visual de
la vista previa pasó; la apariencia final en el lanzador del teléfono queda
pendiente de comprobar.

El icono predeterminado de Flutter se reemplazó por el birrete del logo de UTP
Enfoque, blanco con detalle rosa sobre rojo #C8102E. Las letras del logo dentro
de la app siguen como texto. No cambia el icono de campana de las notificaciones.

tool/build_launcher_icons.py reproduce los recursos desde el SVG editable:
diez PNG para cinco densidades, icono circular, capas vectoriales adaptables en
API 26 y capa monocroma en API 33 para temas del sistema. El primer plano ocupa
56dp de un lienzo de 108dp y queda centrado dentro de la zona segura. El vector
fuente está en assets/branding/app_icon.svg y la vista previa en
evidence/launcher-variants-0.1.12.png. El generador requiere Python con Pillow.

Después de que el usuario ejecutó la migración y confirmó que aparecen las
opciones, se repitieron las sondas anónimas de solo lectura: get_account_state
y account_lifecycle con limit=0 devuelven 401/42501 por falta de permisos del
rol anónimo, en lugar de los errores de objetos ausentes anteriores. Esto
confirma que existen y no se exponen al acceso anónimo. No se modificó la base
desde el agente ni se consultaron filas. La ejecución de Cron y las operaciones
de cuenta con un usuario real no se comprobaron con estas sondas.

Pendientes para la entrega: probar en Android dictado y recordatorios con la app
cerrada, desactivación/reactivación y solicitud/cancelación de eliminación;
actualizar los casos de cuenta del plan de pruebas de 0.1.9; realizar sesiones
de usabilidad y registrar sus resultados; reunir evidencias, PPT y guion de demo
y comprobar el acceso al código o las instrucciones de instalación. Las 102
pruebas de Flutter aprobadas en 0.1.11 siguen siendo la validación funcional
anterior; este cambio de recursos Android no altera el código Dart.

## Materiales de entrega final · Grupo 4 · 23 de noviembre de 2026

La carpeta entrega/Proyecto_Final_UTP_Enfoque_G4 reúne el APK 0.1.12+13,
el código fuente sin configuración local ni claves de firma, evidencias de
interfaz y cinco documentos Word editables. PRIMERO_ABRIR.html permite recorrer
el paquete después de extraerlo. El archivo de distribución es
entrega/UTP_Enfoque_Grupo4_Proyecto_Final.zip.

El plan actualizado contiene 28 casos funcionales y sustituye los instrumentos
de 0.1.9, conservados en entrega/evaluacion/historico_0.1.9. Incluye solicitud y
cancelación de eliminación durante 30 días, desactivación, coachmarks, estados,
accesibilidad y permisos. El registro manual comienza con todos los casos NE
(no ejecutado); los resultados anteriores de pruebas automáticas se documentan
por separado y no equivalen a una ejecución en el teléfono de exposición.

Los instrumentos de usabilidad proponen cinco tareas para sesiones con 3 a 5
estudiantes. Todavía no se realizaron estas sesiones: las fichas individuales,
los tiempos, hallazgos y conclusiones permanecen en blanco. La guía incluye
instalación, un guion de demostración y la lista de pendientes para el equipo.

La presentación editable tiene 16 diapositivas y se entrega en el chat de Codex,
en la página page_a5603069de6c8191b9180fcd9456a48a, con referencia
artifact_external_a97aafc7-68fb-4932-b7bb-1815771ebdb6. Se debe descargar como
PowerPoint desde su visor y colocar la copia en Presentacion antes de subir el
trabajo al aula. El ZIP no incluye un PPTX descargado.

Los documentos (18 páginas en total) y las 16 diapositivas se revisaron
visualmente. Quedan pendientes las pruebas físicas de Android registradas,
las sesiones con estudiantes, la incorporación de resultados reales, la
validación del texto de términos y privacidad por el equipo y el ensayo final.
No se modificó el comportamiento de la app ni el archivo de Figma para preparar
estos materiales.

## Historial de validación

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

Las pruebas cubren la interpretación del dictado, las fechas ambiguas, el guardado
al reabrir, la finalización con deshacer y el escalado del texto en el flujo local.
Las pruebas con servidor simulado comprueban el filtro por propietario, el cambio
de cuenta, el cierre de pantallas al terminar sesión y el registro que espera la
confirmación por código, rechazo de códigos incorrectos y reenvío. El registro se verifica
con texto al 200 %, teclado abierto y pantalla estrecha. Las capturas de sus
pantallas se guardan en evidence/registro-*.png para comparar con Figma.
Las fuentes Plus Jakarta Sans y Michroma se incluyen con sus licencias OFL en
assets/fonts. Los SVG provienen de las pantallas originales de UTP Enfoque.

Validación de 0.1.5: flutter analyze --no-pub sin incidencias, flutter test
--no-pub con 40 pruebas aprobadas y APK debug conectado a Supabase compilado.
La verificación automática utiliza respuestas de Auth simuladas; la recepción
y validación de un código real en el teléfono se comprueban manualmente.
Validación de 0.1.6: flutter analyze --no-pub sin incidencias y flutter test
--no-pub con 46 pruebas aprobadas. Las seis pruebas nuevas cubren recuperación.
Validación de 0.1.7: flutter analyze --no-pub sin incidencias, 57 pruebas unitarias
y de pantallas aprobadas, y una prueba de notificación nativa aprobada en Android
emulado. Después del ajuste de validación al volver de permisos se repitieron las
cuatro pruebas de inicio/formulario, todas aprobadas. Las capturas del saludo y
las cuatro pestañas están en evidence/inicio-0*.png.
Validación de 0.1.8: flutter analyze --no-pub sin incidencias y flutter test
--no-pub con 78 pruebas aprobadas. Los casos nuevos cubren duraciones habladas,
negación, ambigüedad, conservación de campos y la actualización del desplegable,
guardado y cancelación desde el formulario. Se inyectaron transcripciones en
las pruebas; no se simuló audio del micrófono ni se repitió la prueba nativa de
notificaciones, cuyo servicio permanece igual que en 0.1.7.
Evidencia del correo guardado: evidence/correo-otp-configurado.jpg. La vista
previa conserva la variable Token; Supabase la sustituye al enviar cada correo.
