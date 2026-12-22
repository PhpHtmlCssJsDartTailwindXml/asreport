# Reportes de Terreno

App Flutter + Supabase para Action Soluciones. Los supervisores registran en
terreno la jornada (fotos, descripción, avance) y la app genera el reporte
**Word** con el mismo formato que se armaba a mano. Antes de enviarlo al cliente
pasa por revisión.

## Flujo
1. **Nueva jornada** → elegir sitio. Se copian de la jornada anterior: personal,
   observaciones ("a tener en consideración"), diagramas y el avance por etapas.
2. Completar horas, especialidad (RF / OO.EE, solo va en la portada), descripción
   y el **avance por etapas**. Las etapas son propias de cada sitio: se copian de
   la jornada anterior; un sitio nuevo puede copiarlas de otro sitio. Se ordenan
   arrastrándolas. Cada etapa se mide **por cantidad** (ej. 5 de 10 antenas: el %
   se calcula solo y se acumula entre jornadas) o **por porcentaje**. El
   Porcentaje TOTAL es el promedio de las etapas; se puede fijar a mano.
3. Subir fotos por sección (avances, diagramas, documentación diaria, personal).
   La descripción bajo cada foto es opcional. Las fotos se cambian de celda
   manteniéndolas presionadas y arrastrándolas (en Personal en Terreno los pies
   "Supervisor" / "Técnicos" quedan fijos en su celda).
4. **Generar reporte Word** → abrir/compartir (Word, WhatsApp, correo).
5. Estados: **Borrador** → *Enviar a revisión* → **En revisión** → (admin)
   *Aprobar* → **Aprobado** → (admin) *Marcar como enviado al cliente* → **Enviado**.
   Al aprobar se guardan el Word y el **PDF** (mismo formato, `lib/pdf/report_pdf.dart`)
   en Storage (bucket `reportes`) y se habilita *Exportar PDF*. Aprobado o Enviado
   queda **bloqueado para todos** (admin incluido; también eliminarlo): para editar,
   un admin lo vuelve a borrador con confirmación y el PDF aprobado se descarta.

6. **Reportes por sitio** (menú, o el ícono de carpeta en Sitios): sitios ordenados
   por su último envío; dentro, los reportes enviados del más reciente al más antiguo,
   luego aprobados y en proceso. Cada uno se abre como PDF (visor en la app), Word o jornada.

7. **Revisión con observaciones e historial:** al devolver un reporte el admin escribe
   qué corregir (el supervisor lo ve en la jornada). El historial (menú ⋮ → Historial)
   lo registra el servidor: quién creó, editó, envió, devolvió, aprobó y envió.
8. **Word corregido a mano:** se puede subir un .docx (validado, sin macros) como
   versión oficial; al aprobar se sube el PDF exportado desde ese Word o se genera.

## Usuarios y roles
- **Administrador**: ve y edita todo, gestiona sitios, personal y usuarios
  (menú → Usuarios), marca reportes como enviados.
- **Supervisor**: ve todos los reportes, crea y edita los suyos (hasta que se
  envían), puede agregar sitios y personal nuevos.
- Las cuentas las crea un admin desde la app (solo correos `@actionsoluciones.cl`)
  con una contraseña temporal; al primer ingreso se pide cambiarla.
- Un registro directo a la API queda desactivado y sin acceso. Aun así conviene
  apagar "Allow new users to sign up" en Supabase (Authentication → Sign In / Providers).

## Código
- `lib/word/report_docx.dart` – genera el Word sobre `assets/plantilla_reporte.docx`
  (el reporte original con el contenido vaciado: encabezado, logo y estilos salen de ahí)
- `lib/screens/` – pantallas (`report_doc_screen.dart`: Word y flujo de revisión,
  `users_screen.dart`: gestión de usuarios)
- `supabase/migrations/` – esquema y reglas de acceso (RLS)
- `supabase/functions/admin-users/` – crea/edita usuarios (usa la clave de servicio)

## Desarrollo
```
flutter run                 # Android / iOS / web
flutter test                # incluye prueba de generación del Word
flutter test test/report_docx_test.dart --dart-define=FOTOS=<carpeta> --dart-define=OUT=muestra.docx
```

## Documentación y pruebas
- `docs/plan-de-pruebas.md` – plan de pruebas funcionales, de seguridad y de carga
- `docs/play-store.md` – publicación en Google Play (firma, ficha, seguridad de datos)
- `docs/politica-privacidad.md` – política de privacidad (publicar en una URL pública)
- `tool/pruebas_seguridad.sh` – pruebas automáticas de permisos e inyección contra el servidor
- `tool/k6/carga.js` – prueba de carga con k6 (usar un proyecto de pruebas)
- `tool/make_icon.dart` – genera los íconos desde el logo

## Publicación
```
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```
La firma usa `android/key.properties` (fuera de GitHub). Ver `docs/play-store.md`.
