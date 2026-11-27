# Trabajo del equipo

`main` contiene el estado integrado del MVP. Crear una rama para cada cambio real, por ejemplo `codex/documentacion-entrega`, `codex/evaluacion-usabilidad` o `codex/correcciones-android`.

## Flujo de trabajo

1. Actualizar `main` y crear la rama de trabajo.
2. Realizar un cambio concreto y revisar el diff.
3. Ejecutar las comprobaciones apropiadas para ese cambio.
4. Crear un commit descriptivo y subir la rama.
5. Abrir un pull request hacia `main`, describir el resultado y pedir revisión a un compañero.
6. Integrar después de la revisión y las comprobaciones.

```sh
git switch main
git pull --ff-only
git switch -c codex/correcciones-android
# Editar y verificar los archivos.
git add <archivos-del-cambio>
git commit -m "fix: corregir el comportamiento observado en Android"
git push -u origin codex/correcciones-android
```

Los nombres son ejemplos: no crear ramas vacías para simular trabajo anterior. Los commits de incorporación del MVP se realizan en la fecha actual. No modificar fechas ni atribuir autoría a otra persona.

## Ejemplos de mensajes

- `feat: incorporar MVP existente de UTP Enfoque 0.1.12`
- `docs: preparar instrucciones e instrumentos de entrega`
- `ci: verificar Flutter en cada propuesta de cambio`
- `fix: conservar el formulario al perder la conexión`
- `test: cubrir una frase ambigua de recordatorio`

Antes de un pull request con cambios Dart, ejecutar desde `utp_enfoque`:

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

No publicar configuración local, claves de firma, credenciales, datos de estudiantes, correos de prueba ni capturas de paneles de administración. Los APK y paquetes de entrega van en Releases y no en el historial de código.

La evaluación debe conservar resultados reales y anonimizados. Las capturas de pruebas de widgets no cuentan como sesiones de usabilidad. Registrar por separado las pruebas automáticas, las pruebas físicas y las sesiones con participantes.

