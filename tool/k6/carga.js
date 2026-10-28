// Prueba de carga con k6 (https://k6.io). Simula supervisores usando la app:
// abrir el listado, entrar a una jornada (fotos, personal, avance) y subir
// una foto. Mide tiempos de respuesta y errores con 10 → 50 → 100 usuarios.
//
// IMPORTANTE: correrla contra un proyecto de PRUEBAS, no el de producción
// (las fotos de prueba quedan en una carpeta "carga/" que hay que limpiar).
//
//   k6 run -e SUPA_URL=https://xxxx.supabase.co -e SUPA_KEY=sb_publishable_... \
//          -e EMAIL=supervisor.prueba@actionsoluciones.cl -e PASSWORD=... \
//          tool/k6/carga.js
import http from 'k6/http';
import { check, sleep } from 'k6';

const U = __ENV.SUPA_URL;
const K = __ENV.SUPA_KEY;

export const options = {
  scenarios: {
    supervisores: {
      executor: 'ramping-vus',
      stages: [
        { duration: '1m', target: 10 },
        { duration: '2m', target: 50 },
        { duration: '2m', target: 100 },
        { duration: '1m', target: 0 },
      ],
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'], // menos de 1 % de errores
    'http_req_duration{tipo:lectura}': ['p(95)<1000'], // 95 % bajo 1 s
    'http_req_duration{tipo:foto}': ['p(95)<4000'], // subir foto bajo 4 s
  },
};

// Inicia sesión una vez y comparte el token (no satura el login).
export function setup() {
  const r = http.post(
    `${U}/auth/v1/token?grant_type=password`,
    JSON.stringify({ email: __ENV.EMAIL, password: __ENV.PASSWORD }),
    { headers: { apikey: K, 'Content-Type': 'application/json' } },
  );
  check(r, { 'login ok': (x) => x.status === 200 });
  return { token: r.json('access_token') };
}

// Foto de ~300 KB, similar a una foto ya reducida por la app.
const foto = new Uint8Array(300 * 1024).fill(0xff);

export default function (data) {
  const h = { apikey: K, Authorization: `Bearer ${data.token}` };
  const lectura = { headers: h, tags: { tipo: 'lectura' } };

  const lista = http.get(
    `${U}/rest/v1/reports?select=*,site:sites(*)&order=start_at.desc&limit=200`,
    lectura,
  );
  check(lista, { 'listado 200': (r) => r.status === 200 });
  sleep(1);

  const reportes = lista.json() || [];
  if (reportes.length > 0) {
    const id = reportes[Math.floor(Math.random() * reportes.length)].id;
    http.batch([
      ['GET', `${U}/rest/v1/report_photos?report_id=eq.${id}&order=sort_order`, null, lectura],
      ['GET', `${U}/rest/v1/report_staff?report_id=eq.${id}&select=*,employee:employees(*)`, null, lectura],
      ['GET', `${U}/rest/v1/report_progress?report_id=eq.${id}&order=sort_order`, null, lectura],
    ]);
  }
  sleep(2);

  // 1 de cada 5 iteraciones sube una foto.
  if (Math.random() < 0.2) {
    const r = http.post(
      `${U}/storage/v1/object/fotos/carga/${__VU}-${__ITER}-${Date.now()}.jpg`,
      foto.buffer,
      { headers: { ...h, 'Content-Type': 'image/jpeg' }, tags: { tipo: 'foto' } },
    );
    check(r, { 'foto subida': (x) => x.status === 200 });
  }
  sleep(3);
}
