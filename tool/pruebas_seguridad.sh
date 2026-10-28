#!/usr/bin/env bash
# Pruebas de seguridad del servidor (permisos por rol, bloqueo de aprobados,
# historial, archivos). Usa la API real, igual que lo haría un atacante.
#
# Requisitos: bash, curl, python. Crear antes 3 cuentas de prueba desde la app
# (Usuarios): un admin y dos supervisores, con su clave ya cambiada.
#
#   export SUPA_URL=https://xxxx.supabase.co
#   export SUPA_KEY=sb_publishable_...
#   export ADMIN_EMAIL=... ADMIN_PASS=...
#   export SUP_EMAIL=...   SUP_PASS=...
#   export SUP2_EMAIL=...  SUP2_PASS=...
#   bash tool/pruebas_seguridad.sh
#
# Crea un reporte de prueba (jornada 9xx) y lo borra al final.
set -u
U="$SUPA_URL"; K="$SUPA_KEY"
ok=0; fail=0
pass() { echo "  ✔ $1"; ok=$((ok + 1)); }
bad()  { echo "  ✘ $1 → $2"; fail=$((fail + 1)); }

tok() {
  curl -s "$U/auth/v1/token?grant_type=password" -H "apikey: $K" \
    -H 'Content-Type: application/json' -d "{\"email\":\"$1\",\"password\":\"$2\"}" |
    python -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))"
}
# rest METODO RUTA TOKEN [JSON] → imprime "cuerpo|código"
rest() {
  curl -s -o /tmp/_body -w '%{http_code}' -X "$1" "$U/rest/v1/$2" -H "apikey: $K" \
    -H "Authorization: Bearer $3" -H 'Content-Type: application/json' \
    -H 'Prefer: return=representation' ${4:+-d "$4"} > /tmp/_code
  echo "$(cat /tmp/_body)|$(cat /tmp/_code)"
}
code() { echo "${1##*|}"; }
body() { echo "${1%|*}"; }
# Éxito "real" en PostgREST: 2xx y al menos una fila afectada.
rows() { body "$1" | python -c "import sys,json;d=json.load(sys.stdin);print(len(d) if isinstance(d,list) else 0)" 2>/dev/null || echo 0; }

A=$(tok "$ADMIN_EMAIL" "$ADMIN_PASS"); S=$(tok "$SUP_EMAIL" "$SUP_PASS"); S2=$(tok "$SUP2_EMAIL" "$SUP2_PASS")
[ -z "$A" ] || [ -z "$S" ] || [ -z "$S2" ] && { echo "No se pudo iniciar sesión con las cuentas de prueba"; exit 2; }

echo "1. Acceso sin sesión"
r=$(rest GET "reports?select=id" "$K"); [ "$(rows "$r")" = 0 ] && pass "anónimo no ve reportes" || bad "anónimo ve reportes" "$r"
r=$(curl -s -o /dev/null -w '%{http_code}' "$U/auth/v1/signup" -H "apikey: $K" -H 'Content-Type: application/json' \
  -d '{"email":"intruso.e2e@actionsoluciones.cl","password":"Intruso12345"}')
echo "  (registro público respondió $r; la cuenta nace desactivada y sin acceso)"

echo "2. Inyección SQL"
# Capa 1: el firewall (Cloudflare) bloquea patrones evidentes con 403.
# Capa 2: lo que pasa el firewall se trata como texto literal (200, sin filas)
# o se rechaza como filtro inválido (400). Nunca debe dar 500 ni datos.
r=$(rest GET "sites?select=code&name=eq.x%27%20OR%20%271%27%3D%271" "$S")
[ "$(code "$r")" = 200 ] && [ "$(rows "$r")" = 0 ] && pass "comilla + OR camuflado se trata como texto" || bad "inyección camuflada" "$r"
r=$(rest GET "sites?select=code&code=eq(1);select" "$S"); [ "$(code "$r")" = 400 ] && pass "filtro malformado rechazado" || bad "filtro malformado" "$r"
for p in "sites?code=eq.%27%3B%20drop%20table%20sites%3B--" "sites?name=ilike.*%27%20or%201%3D1--*" "reports?id=eq.1%20or%201=1"; do
  r=$(rest GET "$p" "$S"); c=$(code "$r")
  [ "$c" != 500 ] && pass "sin efecto: $p ($c)" || bad "error 500 con $p" "$r"
done
r=$(rest GET "sites?select=id&limit=1" "$S"); [ "$(rows "$r")" = 1 ] && pass "la tabla sites sigue existiendo" || bad "sites no responde" "$r"

SITE=$(body "$r" | python -c "import sys,json;print(json.load(sys.stdin)[0]['id'])")
r=$(rest POST reports "$S" "{\"site_id\":\"$SITE\",\"jornada\":$((900 + RANDOM % 99)),\"start_at\":\"2026-01-01T12:00:00Z\",\"end_at\":\"2026-01-01T18:00:00Z\"}")
RID=$(body "$r" | python -c "import sys,json;print(json.load(sys.stdin)[0]['id'])")

echo "3. Roles y propiedad"
r=$(rest PATCH "reports?id=eq.$RID" "$S2" '{"description":"hack"}'); [ "$(rows "$r")" = 0 ] && pass "supervisor no edita reporte ajeno" || bad "editó reporte ajeno" "$r"
r=$(rest PATCH "sites?id=eq.$SITE" "$S" '{"city":"hack"}'); [ "$(rows "$r")" = 0 ] && pass "supervisor no edita sitios" || bad "editó sitio" "$r"
ME=$(curl -s "$U/auth/v1/user" -H "apikey: $K" -H "Authorization: Bearer $S" | python -c "import sys,json;print(json.load(sys.stdin)['id'])")
r=$(rest PATCH "profiles?id=eq.$ME" "$S" '{"role":"admin"}'); [ "$(rows "$r")" = 0 ] && pass "supervisor no se hace admin" || bad "se hizo admin" "$r"
r=$(curl -s -o /dev/null -w '%{http_code}' "$U/functions/v1/admin-users" -H "apikey: $K" -H "Authorization: Bearer $S" \
  -H 'Content-Type: application/json' -d '{"action":"create","email":"x@actionsoluciones.cl","full_name":"x","role":"admin","password":"Prueba12345"}')
[ "$r" = 403 ] && pass "supervisor no gestiona usuarios" || bad "admin-users respondió" "$r"
r=$(curl -s "$U/functions/v1/admin-users" -H "apikey: $K" -H "Authorization: Bearer $A" -H 'Content-Type: application/json' \
  -d '{"action":"create","email":"x@gmail.com","full_name":"x","role":"supervisor","password":"Prueba12345"}')
echo "$r" | grep -q actionsoluciones && pass "solo correos @actionsoluciones.cl" || bad "aceptó otro dominio" "$r"
r=$(rest POST report_events "$S" "{\"report_id\":\"$RID\",\"action\":\"aprobado\"}"); [ "$(code "$r")" -ge 400 ] && pass "historial no se puede falsear" || bad "insertó historial" "$r"
r=$(rest PATCH "reports?id=eq.$RID&select=review_note" "$S" '{"review_note":"hack"}'); body "$r" | grep -q hack && bad "supervisor escribió observación" "$r" || pass "observaciones solo del admin"

echo "4. Archivos"
up() { curl -s -o /dev/null -w '%{http_code}' -X POST "$U/storage/v1/object/reportes/reportes/$RID/prueba.pdf" -H "apikey: $K" \
  -H "Authorization: Bearer $1" -H 'x-upsert: true' -H 'Content-Type: application/pdf' --data-binary '%PDF-1.4 prueba'; }
[ "$(up "$S2")" -ge 400 ] && pass "supervisor no sube archivos a reporte ajeno" || bad "subió a reporte ajeno" ""
[ "$(up "$S")" = 200 ] && pass "autor sube archivos a su reporte" || bad "autor no pudo subir" ""
r=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$U/storage/v1/object/reportes/reportes/$RID/virus.exe" -H "apikey: $K" \
  -H "Authorization: Bearer $S" -H 'Content-Type: application/x-msdownload' --data-binary 'MZ')
[ "$r" -ge 400 ] && pass "rechaza tipos de archivo no permitidos" || bad "aceptó .exe" "$r"

echo "5. Flujo y bloqueo"
r=$(rest PATCH "reports?id=eq.$RID" "$S" '{"status":"aprobado"}'); [ "$(code "$r")" -ge 400 ] && pass "supervisor no aprueba" || bad "supervisor aprobó" "$r"
rest PATCH "reports?id=eq.$RID" "$A" '{"status":"aprobado"}' >/dev/null
r=$(rest PATCH "reports?id=eq.$RID" "$A" '{"description":"x"}'); [ "$(code "$r")" -ge 400 ] && pass "aprobado bloqueado incluso para admin" || bad "editó aprobado" "$r"
r=$(rest DELETE "reports?id=eq.$RID" "$A"); [ "$(code "$r")" -ge 400 ] && pass "aprobado no se puede eliminar" || bad "eliminó aprobado" "$r"
r=$(rest PATCH "reports?id=eq.$RID&select=status" "$A" '{"status":"borrador"}'); [ "$(rows "$r")" = 1 ] && pass "admin lo vuelve a borrador" || bad "no volvió a borrador" "$r"
BIG=$(python -c "print('a'*20001)")
r=$(rest PATCH "reports?id=eq.$RID" "$A" "{\"description\":\"$BIG\"}"); [ "$(code "$r")" -ge 400 ] && pass "rechaza textos gigantes" || bad "aceptó texto de 20 001 caracteres" ""

echo "Limpieza"
curl -s -X DELETE "$U/storage/v1/object/reportes/reportes/$RID/prueba.pdf" -H "apikey: $K" -H "Authorization: Bearer $A" >/dev/null
rest DELETE "reports?id=eq.$RID" "$A" >/dev/null
echo
echo "Resultado: $ok correctas, $fail con problemas"
[ "$fail" = 0 ]
