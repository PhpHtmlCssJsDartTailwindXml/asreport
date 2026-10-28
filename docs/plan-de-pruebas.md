# Plan de pruebas — Reportes de Terreno

**Versión:** 1.0 · **Fecha:** 27-10-2026 · **Responsable:** Grace Alvarez

## 1. Objetivo y alcance
Verificar que la app cumple su función en terreno, que es **segura** y que
**responde bien con muchos usuarios** antes de publicarla en Play Store y
abrirla a los usuarios finales.

| Tipo de prueba | Qué se busca | Cómo |
|---|---|---|
| Funcional | Cada función hace lo que debe | Casos de prueba manuales (sección 4) |
| Permisos | Cada rol ve y hace solo lo suyo | Matriz (sección 5) + script automático |
| Seguridad | Sin accesos indebidos, inyecciones ni fugas | Script + herramientas (sección 6) |
| Rendimiento y carga | Tiempos de respuesta y cuántos usuarios soporta | k6 + medición en teléfono (sección 7) |
| Compatibilidad | Funciona en distintos teléfonos | Equipos de la sección 8 |
| Aceptación | El usuario final aprueba | Jornadas reales en terreno |

## 2. Ambientes
- **Pruebas funcionales:** proyecto actual, con cuentas de prueba.
- **Pruebas de carga y seguridad intensiva:** en un **proyecto Supabase aparte**
  (copia de pruebas), nunca contra producción.
- **App:** APK firmado de la última versión (instalado por cable o Play Store,
  prueba cerrada).

## 3. Cuentas de prueba
| Rol | Uso |
|---|---|
| Administrador A | Aprobar, devolver, gestionar usuarios |
| Supervisor S1 | Crear y editar sus jornadas |
| Supervisor S2 | Verificar que no puede tocar lo de S1 |
| Cuenta desactivada | Verificar que no entra |

## 4. Casos de prueba funcionales
Resultado: ✔ correcto · ✘ falla (registrar defecto, sección 9).

### 4.1 Ingreso y cuentas
| ID | Caso | Resultado esperado |
|---|---|---|
| L-01 | Ingresar con correo y clave correctos | Entra al inicio |
| L-02 | Clave incorrecta | "Correo o contraseña incorrectos" |
| L-03 | Primer ingreso con clave temporal | Obliga a cambiarla; no deja seguir sin hacerlo |
| L-04 | Cuenta desactivada | "Tu cuenta está desactivada" |
| L-05 | Cerrar sesión y volver a abrir la app | Pide ingresar de nuevo |
| L-06 | Cerrar la app sin cerrar sesión | Al abrir, sigue la sesión |
| U-01 | Admin crea usuario @actionsoluciones.cl | Se crea y muestra clave temporal para copiar |
| U-02 | Admin crea usuario con otro dominio | Lo rechaza |
| U-03 | Cambiar rol, desactivar, restablecer clave | Se aplica y se refleja al ingresar |
| U-04 | Admin intenta desactivarse a sí mismo | No lo permite |

### 4.2 Sitios y personal
| ID | Caso | Resultado esperado |
|---|---|---|
| S-01 | Supervisor agrega sitio nuevo | Se crea |
| S-02 | Supervisor intenta editar un sitio | No puede (solo admin) |
| S-03 | Agregar trabajador con RUT inválido | "RUT inválido" |
| S-04 | Buscar sitio/personal sin tildes ("tecnico") | Encuentra "Técnico" |

### 4.3 Jornada (registro en terreno)
| ID | Caso | Resultado esperado |
|---|---|---|
| J-01 | Nueva jornada de un sitio con jornadas previas | Número siguiente; copia personal, observaciones, diagramas, etapas y especialidad |
| J-02 | Nueva jornada de sitio nuevo | Parte con la lista base de etapas |
| J-03 | Cambiar fechas (término antes del inicio) | No deja guardar |
| J-04 | Elegir especialidad RF / OO.EE | Se guarda; sale solo en la portada del Word/PDF |
| J-05 | Editar y salir sin guardar | Guarda al salir |
| J-06 | Eliminar jornada en borrador | Se elimina con sus fotos |

### 4.4 Fotos
| ID | Caso | Resultado esperado |
|---|---|---|
| F-01 | Tomar foto con cámara | Se sube y aparece |
| F-02 | Elegir varias de la galería | Se suben todas con barra de progreso |
| F-03 | Sin conexión al subir | Mensaje de error claro, sin cerrar la app |
| F-04 | Agregar/editar descripción opcional | Se guarda; vacía no genera fila vacía en el Word |
| F-05 | Arrastrar foto a otra celda | Se intercambian; en "Personal en Terreno" los pies quedan fijos |
| F-06 | Foto vertical tomada con el teléfono girado | Sale derecha en el Word/PDF |

### 4.5 Avance por etapas
| ID | Caso | Resultado esperado |
|---|---|---|
| A-01 | Cambiar % y nombre de una etapa | Se guarda |
| A-02 | Ordenar etapas arrastrando | Orden se respeta en el Word |
| A-03 | Copiar etapas de otro sitio | Reemplaza la lista con % en 0 (pide confirmación) |
| A-04 | Fijar Porcentaje TOTAL / usar promedio | Se refleja en el Word |

### 4.6 Reporte Word y PDF
| ID | Caso | Resultado esperado |
|---|---|---|
| W-01 | Generar Word | Mismo formato que el original (FB100/ZU092): encabezado, portada, tablas |
| W-02 | Abrir/compartir Word por WhatsApp/correo | Llega y abre en Word |
| W-03 | Jornada con 40+ fotos | Se genera sin cerrar la app; 4 fotos por página |
| W-04 | Vista previa PDF antes de aprobar | Se ve; no deja compartir ni imprimir |
| W-05 | Ver/Exportar PDF aprobado | Igual al Word; se comparte e imprime |
| W-06 | Subir Word corregido a mano (.docx) | Queda como oficial; se registra en historial |
| W-07 | Subir archivo que no es Word / Word con macros | Lo rechaza |
| W-08 | Aprobar con Word corregido: subir PDF exportado | Ese PDF queda como el oficial |

### 4.7 Revisión, aprobación y bloqueo
| ID | Caso | Resultado esperado |
|---|---|---|
| R-01 | Supervisor envía a revisión | Estado "En revisión" |
| R-02 | Admin devuelve con observación | Supervisor ve el aviso naranjo con la observación |
| R-03 | Supervisor corrige y reenvía | La observación desaparece; queda en el historial |
| R-04 | Admin aprueba | Se guardan Word y PDF; estado "Aprobado" |
| R-05 | Editar/eliminar un aprobado (cualquier rol) | Bloqueado |
| R-06 | Admin "Volver a borrador" | Pide confirmación; descarta el PDF; vuelve a editarse |
| R-07 | Marcar como enviado | Registra fecha y hora de envío |
| H-01 | Ver historial | Muestra quién y cuándo: creó, editó, envió, devolvió (con observación), aprobó, envió |

### 4.8 Consulta
| ID | Caso | Resultado esperado |
|---|---|---|
| V-01 | Reportes por sitio | Sitios ordenados por último envío |
| V-02 | Reportes de un sitio | Enviados (el último arriba), aprobados, en proceso |
| V-03 | Filtros del inicio (míos, estado) y búsqueda | Filtran correctamente |

## 5. Matriz de permisos
| Acción | Admin | Supervisor (propio) | Supervisor (ajeno) |
|---|:-:|:-:|:-:|
| Ver reportes | ✔ | ✔ | ✔ (solo lectura) |
| Crear jornada | ✔ | ✔ | — |
| Editar borrador / en revisión | ✔ | ✔ | ✘ |
| Editar aprobado / enviado | ✘ (volver a borrador) | ✘ | ✘ |
| Devolver con observación / aprobar / marcar enviado | ✔ | ✘ | ✘ |
| Agregar sitio / trabajador | ✔ | ✔ | — |
| Editar sitio / trabajador | ✔ | ✘ | ✘ |
| Gestionar usuarios | ✔ | ✘ | ✘ |

La parte de servidor de esta matriz se verifica sola con
`tool/pruebas_seguridad.sh` (22 verificaciones; resultado actual: 22/22).

## 6. Pruebas de seguridad

### 6.1 Ya implementado en la app
- Reglas de acceso **en el servidor** (RLS): aunque alguien modifique la app,
  no puede ver ni cambiar lo que su rol no permite.
- Sin SQL armado a mano: la base se consulta con filtros parametrizados
  (PostgREST), y además el firewall de Cloudflare bloquea patrones de ataque.
- Historial escrito solo por el servidor (no falsificable desde la app).
- Archivos subidos validados por contenido (no solo por extensión), sin macros,
  con tamaño máximo y solo en reportes que el usuario puede editar.
- Límites de largo en todos los textos.
- Sesión guardada **cifrada** en el teléfono; sin respaldo automático de datos;
  solo conexiones HTTPS.
- App ofuscada al compilar (más difícil de analizar).
- Registro público bloqueado: las cuentas solo las crea un admin.

### 6.2 Herramientas recomendadas (gratuitas)
| Herramienta | Qué revisa | Cuándo |
|---|---|---|
| `tool/pruebas_seguridad.sh` | Permisos por rol, inyección SQL, archivos, bloqueo | Antes de cada versión |
| **Supabase Security Advisor** (panel de Supabase) | Configuración de la base y reglas de acceso | Después de cada cambio a la base |
| **MobSF** (Mobile Security Framework) | Analiza el APK: permisos, claves expuestas, cifrado, configuración insegura | Antes de publicar |
| **OWASP ZAP** | Ataca la API como un hacker (inyecciones, cabeceras, autenticación) | Una vez antes de publicar, contra el proyecto de pruebas |
| **Dependabot** (GitHub) | Avisa si una librería usada tiene vulnerabilidades conocidas | Permanente (activar en el repo) |
| **Lista OWASP MASVS** | Checklist estándar de seguridad para apps móviles | Revisión final |

### 6.3 Pendiente en el panel de Supabase (configuración, no código)
- Desactivar "Allow new users to sign up" (hoy ya está bloqueado por la base).
- Exigir contraseñas más fuertes y activar la protección contra contraseñas
  filtradas (requiere plan Pro).

## 7. Rendimiento y carga
**Herramienta:** k6 (gratuita). Script listo: `tool/k6/carga.js`.

| Escenario | Usuarios simultáneos | Meta |
|---|---|---|
| Uso normal | 10 | 95 % de respuestas < 1 s, 0 % errores |
| Día pesado | 50 | 95 % < 1 s, < 1 % errores |
| Estrés | 100+ | Encontrar el punto de quiebre |
| Subida de fotos | 20 % de las acciones | 95 % < 4 s |

**En el teléfono** (Flutter DevTools / cronómetro):
- Abrir la app: < 3 s. Generar Word con 40 fotos: < 30 s. Subir 10 fotos: < 1 min con 4G.

**Capacidad estimada (a confirmar con k6):** el servidor atiende sin problema a
decenas de supervisores trabajando a la vez. El límite real lo pone el plan de
Supabase en **espacio para fotos** (gratis: 1 GB ≈ 3.000 fotos; Pro: 100 GB) y
en tráfico mensual de descarga, no la cantidad de usuarios.

## 8. Equipos de prueba
- Android gama alta (Samsung S-series) — ya probado.
- Android gama media/baja (ej. Samsung A-series, 3–4 GB RAM).
- Android 10 o anterior, si existe en el equipo de terreno.
- Pantalla pequeña y tablet (opcional).

## 9. Registro de defectos
Para cada falla: ID del caso, teléfono, pasos, captura y severidad:

| Severidad | Ejemplo | Plazo |
|---|---|---|
| Crítica | Se cae la app, se pierden datos, alguien accede a lo que no debe | Corregir antes de seguir |
| Alta | Una función principal no funciona | Antes de publicar |
| Media | Funciona con un rodeo / error de formato | Antes de usuarios finales |
| Baja | Detalle visual o de texto | Siguiente versión |

## 10. Criterios para aprobar
- 100 % de los casos críticos (L, J, F, W, R) correctos.
- 0 defectos críticos o altos abiertos.
- `tool/pruebas_seguridad.sh` 100 % correcto y MobSF sin hallazgos altos.
- k6 cumple las metas de "Uso normal" y "Día pesado".

## 11. Cronograma
| Etapa | Fecha |
|---|---|
| Funciones pendientes de esta semana | hasta vie 30-10 |
| Pruebas internas (esta lista completa) | desde lun 2-11 |
| Publicación en Play Store (prueba cerrada) | tras pruebas internas |
| Pruebas con usuarios finales en terreno | tras aprobación de Google |
| Versión iOS / App Store | en paralelo |
