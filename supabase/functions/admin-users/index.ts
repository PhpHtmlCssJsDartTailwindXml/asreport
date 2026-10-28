// Gestión de usuarios para administradores: crear, cambiar rol/nombre,
// activar/desactivar y restablecer contraseña. Usa la clave de servicio,
// por eso vive en el servidor y valida que quien llama sea admin activo.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.57.4";

const DOMINIO = "@actionsoluciones.cl";
const BAN_INDEFINIDO = "876000h"; // ~100 años

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

const fail = (message: string, status = 400) => json({ error: message }, status);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail("Método no permitido", 405);

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  // Quién llama: token válido + perfil admin activo.
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return fail("No autenticado", 401);
  const { data: caller, error: callerErr } = await admin.auth.getUser(token);
  if (callerErr || !caller.user) return fail("Sesión inválida", 401);
  const { data: callerProfile } = await admin
    .from("profiles").select("role, active").eq("id", caller.user.id).maybeSingle();
  if (callerProfile?.role !== "admin" || !callerProfile.active) {
    return fail("Solo un administrador puede gestionar usuarios", 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("Cuerpo inválido");
  }
  const action = body.action;

  if (action === "create") {
    const email = String(body.email ?? "").trim().toLowerCase();
    const fullName = String(body.full_name ?? "").trim();
    const role = body.role === "admin" ? "admin" : "supervisor";
    const signoff = body.signoff === "atenta" ? "atenta" : "atento";
    const password = String(body.password ?? "");
    if (!email.endsWith(DOMINIO) || email.length <= DOMINIO.length) {
      return fail(`El correo debe terminar en ${DOMINIO}`);
    }
    if (!fullName) return fail("Falta el nombre");
    if (password.length < 8) return fail("La contraseña debe tener al menos 8 caracteres");

    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
      app_metadata: { role },
    });
    if (error) {
      const dup = /already|registered|exists/i.test(error.message);
      return fail(dup ? "Ya existe un usuario con ese correo" : error.message);
    }
    // El perfil nace inactivo (ver handle_new_user); aquí se activa con su rol.
    const { error: profErr } = await admin.from("profiles").update({
      full_name: fullName,
      role,
      signoff,
      active: true,
      must_change_password: true,
    }).eq("id", data.user.id);
    if (profErr) {
      await admin.auth.admin.deleteUser(data.user.id);
      return fail(profErr.message);
    }
    return json({ id: data.user.id });
  }

  const id = String(body.id ?? "");
  if (!id) return fail("Falta el usuario");
  const { data: target } = await admin
    .from("profiles").select("id").eq("id", id).maybeSingle();
  if (!target) return fail("Usuario no encontrado", 404);

  if (action === "update") {
    const changes: Record<string, unknown> = {};
    if (typeof body.full_name === "string" && body.full_name.trim()) {
      changes.full_name = body.full_name.trim();
    }
    if (body.role === "admin" || body.role === "supervisor") changes.role = body.role;
    if (typeof body.active === "boolean") changes.active = body.active;
    if (body.signoff === "atenta" || body.signoff === "atento") changes.signoff = body.signoff;

    // Evita que un admin se quite el acceso a sí mismo y deje la app sin admin.
    if (id === caller.user.id && (changes.role === "supervisor" || changes.active === false)) {
      return fail("No puedes quitarte el rol de admin ni desactivarte a ti mismo");
    }
    if (Object.keys(changes).length === 0) return fail("Nada que cambiar");

    const { error } = await admin.from("profiles").update(changes).eq("id", id);
    if (error) return fail(error.message);

    const authChanges: Record<string, unknown> = {};
    if (changes.role) authChanges.app_metadata = { role: changes.role };
    if (changes.full_name) authChanges.user_metadata = { full_name: changes.full_name };
    if (typeof changes.active === "boolean") {
      authChanges.ban_duration = changes.active ? "none" : BAN_INDEFINIDO;
    }
    if (Object.keys(authChanges).length) {
      const { error: authErr } = await admin.auth.admin.updateUserById(id, authChanges);
      if (authErr) return fail(authErr.message);
    }
    return json({ ok: true });
  }

  if (action === "reset_password") {
    const password = String(body.password ?? "");
    if (password.length < 8) return fail("La contraseña debe tener al menos 8 caracteres");
    const { error } = await admin.auth.admin.updateUserById(id, { password });
    if (error) return fail(error.message);
    await admin.from("profiles").update({ must_change_password: true }).eq("id", id);
    return json({ ok: true });
  }

  return fail("Acción desconocida");
});
