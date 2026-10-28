# Publicación en Google Play

## 1. Antes de subir
- [ ] Confirmar en Play Console el **tipo de cuenta**. Si es *personal creada después
      del 13-nov-2023*, Google exige una **prueba cerrada con 12+ testers durante
      14 días** antes de publicar a producción. Con cuenta de organización no.
- [ ] Publicar `docs/politica-privacidad.md` en una URL pública (ej. sitio de
      Action Soluciones) y completar el correo de contacto.
- [ ] Respaldar la **clave de firma** (ver abajo). Sin ella no se pueden publicar
      actualizaciones.
- [ ] Logo en alta resolución para el ícono de la ficha (hoy `assets/icon/play_store_512.png`
      sale de un logo pequeño y se ve algo suave).

## 2. Clave de firma (upload key)
- Archivo: `C:\Users\grace\claves\reportes-terreno\upload-keystore.jks`
- Contraseña y alias: `android/key.properties` (copia en la misma carpeta de claves).
- **Nunca** subirlos a GitHub (están en `.gitignore`). Guardar una copia en un
  lugar seguro de la empresa (gestor de contraseñas / bóveda).
- Al publicar, activar **Play App Signing** (Google guarda la clave final de la app).

## 3. Generar el paquete para Play Store
```
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```
Sube `build/app/outputs/bundle/release/app-release.aab`. Guarda la carpeta
`build/symbols` de esa versión (sirve para leer errores reportados).
Antes de cada versión nueva, subir el número en `pubspec.yaml` (`version: 1.0.1+2`).

## 4. Ficha de la tienda
- Nombre: Reportes Terreno — Action Soluciones
- Descripción corta: Registro de jornadas en terreno y reportes Word/PDF.
- Categoría: Empresa (Business). App interna: usuarios solo con cuenta de la empresa.
- Capturas: mínimo 2 del teléfono (inicio, jornada, reporte).
- **Acceso a la app para revisión de Google:** crear una cuenta de prueba
  (supervisor) y entregar usuario/clave en "Acceso a la app" de Play Console.

## 5. Seguridad de los datos (formulario de Play Console)
| Pregunta | Respuesta |
|---|---|
| ¿Recopila o comparte datos? | Recopila; **no comparte** con terceros |
| Datos personales | Nombre, correo (cuenta); nombre y RUT del personal (otros datos personales) |
| Fotos | Sí (fotos de los trabajos) |
| Ubicación, contactos, pagos | No |
| ¿Cifrado en tránsito? | Sí (HTTPS) |
| ¿El usuario puede pedir eliminar sus datos? | Sí, vía el contacto de la política |
| Finalidad | Funcionalidad de la app y gestión de la cuenta |

## 6. Clasificación de contenido
Cuestionario IARC: app de productividad sin violencia, sin contenido sensible,
sin interacción entre usuarios desconocidos → clasificación "Para todos".
