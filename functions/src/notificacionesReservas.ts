/**
 * notificacionesReservas.ts
 * Enlaces firmados «Aceptar / Rechazar» que llegan al negocio por email.
 *
 * - El email lo envía reservas/notificarReserva.ts (canal único).
 * - Estas HTTP solo CAMBIAN EL ESTADO; las notificaciones al cliente las
 *   envía el mismo disparador único al detectar el cambio.
 * - Token HMAC con caducidad (exp) y de un solo uso (solo actúa sobre
 *   reservas pendientes). Secreto obligatorio: RESERVAS_TOKEN_SECRET.
 */

import { onRequest } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";
import * as admin from "firebase-admin";
import * as crypto from "crypto";
import { escapeHtml } from "./utils/html";
import { leerReserva, formatearFechaHora } from "./reservas/modelo";

const REGION = "europe-west1";
export const RESERVAS_TOKEN_SECRET = defineSecret("RESERVAS_TOKEN_SECRET");

/** Validez de los enlaces del email. */
const VALIDEZ_ENLACE_MS = 7 * 24 * 3600 * 1000;

/** URL pública de las funciones HTTP (sin pasar por hosting). */
const BASE_FUNCIONES = "https://europe-west1-planeaapp-4bea4.cloudfunctions.net";

type Accion = "aceptar" | "rechazar";

function firmar(reservaId: string, empresaId: string, accion: Accion, exp: number): string {
  const secreto = RESERVAS_TOKEN_SECRET.value();
  if (!secreto) throw new Error("RESERVAS_TOKEN_SECRET no configurado");
  return crypto
    .createHmac("sha256", secreto)
    .update(`${reservaId}:${empresaId}:${accion}:${exp}`)
    .digest("hex");
}

function tokenValido(rid: string, eid: string, accion: Accion, exp: string, token: string): boolean {
  const expNum = Number(exp);
  if (!Number.isFinite(expNum) || expNum < Date.now()) return false;
  const esperado = firmar(rid, eid, accion, expNum);
  const a = Buffer.from(esperado);
  const b = Buffer.from(String(token));
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/** Enlaces Aceptar/Rechazar para el email al negocio. */
export function enlacesGestionReserva(reservaId: string, empresaId: string): { aceptar: string; rechazar: string } {
  const exp = Date.now() + VALIDEZ_ENLACE_MS;
  const q = (accion: Accion) =>
    `id=${encodeURIComponent(reservaId)}&empresa=${encodeURIComponent(empresaId)}` +
    `&exp=${exp}&token=${firmar(reservaId, empresaId, accion, exp)}`;
  return {
    aceptar: `${BASE_FUNCIONES}/confirmarReserva?${q("aceptar")}`,
    rechazar: `${BASE_FUNCIONES}/rechazarReserva?${q("rechazar")}`,
  };
}

// ── HTTP: Aceptar / Rechazar ──────────────────────────────────────────────────

function crearHandler(accion: Accion) {
  return async (req: any, res: any) => {
    if (req.method === "OPTIONS") { res.status(204).send(""); return; }
    const q = req.query as Record<string, string>;
    const { id: rid, empresa: eid, token, exp } = q;
    if (!rid || !eid || !token || !exp) {
      res.status(400).send(landing("r", "Enlace inválido", "Faltan parámetros."));
      return;
    }
    if (!tokenValido(rid, eid, accion, exp, token)) {
      res.status(403).send(landing("r", "Enlace no válido o caducado",
        "Gestiona la reserva desde la app de Fluix."));
      return;
    }

    const ref = admin.firestore().collection("empresas").doc(eid).collection("reservas").doc(rid);
    try {
      const snap = await ref.get();
      if (!snap.exists) { res.status(404).send(landing("r", "No encontrada", "Esta reserva no existe.")); return; }
      const r = leerReserva(snap.data()!);

      // Un solo uso: solo se gestiona una reserva pendiente.
      if (r.estado !== "pendiente") {
        res.send(landing("o", "Ya gestionada", `Esta reserva ya está ${escapeHtml(r.estado)}.`));
        return;
      }

      const ft = formatearFechaHora(r.fechaHora);
      if (req.method === "GET") { res.send(formulario(accion, q, r, ft)); return; }

      const texto = String((req.body?.mensaje ?? req.body?.motivo ?? "")).slice(0, 500);
      if (accion === "aceptar") {
        await ref.update({
          estado: "confirmada",
          confirmado_en: admin.firestore.FieldValue.serverTimestamp(),
          gestionado_por: "email",
          ...(texto ? { mensaje_negocio: texto } : {}),
        });
        res.send(landing("g", "¡Reserva confirmada!", "El cliente recibirá la confirmación."));
      } else {
        await ref.update({
          estado: "cancelada",
          motivo_cancelacion: texto || "El negocio no puede atender la reserva",
          rechazado_en: admin.firestore.FieldValue.serverTimestamp(),
          gestionado_por: "email",
        });
        res.send(landing("o", "Reserva rechazada", "Se ha avisado al cliente."));
      }
    } catch (err) {
      console.error(`[${accion}Reserva]`, err);
      res.status(500).send(landing("r", "Error", "No se pudo procesar. Inténtalo desde la app."));
    }
  };
}

export const confirmarReserva = onRequest(
  { region: REGION, secrets: [RESERVAS_TOKEN_SECRET] },
  crearHandler("aceptar")
);

export const rechazarReserva = onRequest(
  { region: REGION, secrets: [RESERVAS_TOKEN_SECRET] },
  crearHandler("rechazar")
);

// ── Plantillas HTML (todo dato del cliente va escapado) ───────────────────────

const CSS = `<style>*{margin:0;padding:0;box-sizing:border-box}body{font-family:'Segoe UI',Arial,sans-serif;background:linear-gradient(135deg,#0D47A1,#1976D2,#0097A7);min-height:100vh;display:flex;align-items:center;justify-content:center;padding:20px}.card{background:white;padding:40px;border-radius:20px;box-shadow:0 20px 60px rgba(0,0,0,.25);max-width:520px;width:100%}h1{font-size:26px;margin-bottom:10px}.info{background:#f8f9fa;padding:16px;border-radius:10px;margin:20px 0;font-size:14px;line-height:1.7}textarea{width:100%;padding:12px;border:2px solid #ddd;border-radius:10px;font-size:14px;font-family:inherit;min-height:100px;resize:vertical;margin:10px 0}label{font-weight:600;color:#333;font-size:14px}button{width:100%;padding:16px;font-size:16px;font-weight:700;border:none;border-radius:10px;cursor:pointer;margin-top:8px}.btn-g{background:#2E7D32;color:white}.btn-r{background:#C62828;color:white}.badge{display:inline-block;padding:8px 16px;border-radius:20px;font-size:13px;font-weight:600;margin-bottom:16px}.g{background:#C8E6C9;color:#1B5E20}.o{background:#FFE0B2;color:#BF360C}.r{background:#FFCDD2;color:#B71C1C}</style>`;

function pagina(cuerpo: string): string {
  return `<!DOCTYPE html><html lang="es"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">${CSS}</head><body><div class="card">${cuerpo}</div></body></html>`;
}

/** `msg` debe venir ya escapado si contiene datos externos. */
function landing(color: "g" | "o" | "r", titulo: string, msg: string): string {
  const em = color === "g" ? "✅" : color === "o" ? "⚠️" : "❌";
  return pagina(`<span class="badge ${color}">${em}</span><h1>${escapeHtml(titulo)}</h1>` +
    `<p style="color:#666;margin-top:8px;">${msg}</p>` +
    `<p style="margin-top:24px;color:#999;font-size:12px;text-align:center;">Puedes cerrar esta ventana.</p>`);
}

function formulario(accion: Accion, q: Record<string, string>, r: ReturnType<typeof leerReserva>, ft: string): string {
  const action = `/${accion === "aceptar" ? "confirmarReserva" : "rechazarReserva"}?` +
    ["id", "empresa", "exp", "token"].map((k) => `${k}=${encodeURIComponent(q[k])}`).join("&");
  const info = `<div class="info"><strong>👤</strong> ${escapeHtml(r.nombre || "Cliente")}<br>` +
    `<strong>📅</strong> ${escapeHtml(ft)}` +
    (r.servicio ? `<br><strong>✂️</strong> ${escapeHtml(r.servicio)}` : "") +
    (r.personas ? `<br><strong>👥</strong> ${escapeHtml(r.personas)} personas` : "") +
    (r.notas ? `<br><strong>💬</strong> ${escapeHtml(r.notas)}` : "") + `</div>`;
  if (accion === "aceptar") {
    return pagina(`<span class="badge g">✅ CONFIRMAR</span><h1>Confirmar reserva</h1>${info}` +
      `<form method="POST" action="${escapeHtml(action)}"><label>Mensaje al cliente (opcional):</label>` +
      `<textarea name="mensaje" maxlength="500" placeholder="Ej: ¡Te esperamos!"></textarea>` +
      `<button type="submit" class="btn-g">✅ Confirmar y avisar</button></form>`);
  }
  return pagina(`<span class="badge r">❌ RECHAZAR</span><h1>Rechazar reserva</h1>${info}` +
    `<form method="POST" action="${escapeHtml(action)}"><label>Motivo:</label>` +
    `<textarea name="motivo" maxlength="500" placeholder="Ej: No hay disponibilidad." required></textarea>` +
    `<button type="submit" class="btn-r">❌ Rechazar y avisar</button></form>`);
}

// ── Email al negocio (lo usa notificarReserva) ────────────────────────────────

export function htmlEmailNuevaReservaNegocio(opts: {
  negocioNombre: string;
  canalLabel: string;
  r: ReturnType<typeof leerReserva>;
  fechaHora: string;
  enlaces?: { aceptar: string; rechazar: string };
}): string {
  const { r } = opts;
  const fila = (k: string, v?: string | null) =>
    v ? `<tr><td style="color:#666;padding:4px 0;width:140px;">${escapeHtml(k)}</td><td>${escapeHtml(v)}</td></tr>` : "";
  const extras = Object.entries(r.camposExtra).map(([k, v]) => fila(`${k}:`, String(v))).join("");
  const botones = opts.enlaces
    ? `<h3 style="text-align:center;color:#0D47A1;margin:28px 0 16px;">¿Qué deseas hacer?</h3>
  <table width="100%"><tr>
    <td align="center" width="50%" style="padding:0 8px;"><a href="${escapeHtml(opts.enlaces.aceptar)}" style="display:block;background:#2E7D32;color:white;text-decoration:none;padding:16px;border-radius:10px;font-size:16px;font-weight:bold;text-align:center;">✅ ACEPTAR</a></td>
    <td align="center" width="50%" style="padding:0 8px;"><a href="${escapeHtml(opts.enlaces.rechazar)}" style="display:block;background:#C62828;color:white;text-decoration:none;padding:16px;border-radius:10px;font-size:16px;font-weight:bold;text-align:center;">❌ RECHAZAR</a></td>
  </tr></table>`
    : `<p style="text-align:center;color:#2E7D32;font-weight:bold;margin-top:20px;">Confirmada automáticamente.</p>`;
  return `<!DOCTYPE html><html><head><meta charset="UTF-8"></head>
<body style="margin:0;padding:0;background:#f4f6fb;font-family:Arial,sans-serif;">
<table width="100%"><tr><td align="center" style="padding:32px 16px;">
<table width="600" style="background:white;border-radius:16px;overflow:hidden;">
<tr><td style="background:linear-gradient(135deg,#0D47A1,#1976D2);padding:32px;text-align:center;">
  <h1 style="margin:0;color:white;font-size:26px;">📅 Nueva reserva</h1>
  <p style="color:rgba(255,255,255,0.85);margin:8px 0 0;"><strong>${escapeHtml(opts.negocioNombre)}</strong> · vía ${escapeHtml(opts.canalLabel)}</p>
</td></tr>
<tr><td style="padding:32px;">
  <table width="100%">
    ${fila("👤 Cliente:", r.nombre || "Cliente")}
    ${fila("📧 Email:", r.email)}
    ${fila("📞 Teléfono:", r.telefono)}
    ${fila("📅 Fecha:", opts.fechaHora)}
    ${fila("✂️ Servicio:", r.servicio)}
    ${fila("👥 Personas:", r.personas)}
    ${fila("📍 Zona:", r.zona)}
    ${fila("⚠️ Alérgenos:", r.alergenos)}
    ${fila("💬 Notas:", r.notas)}
    ${extras}
  </table>
  ${botones}
  <p style="text-align:center;color:#999;font-size:12px;margin-top:20px;">También puedes gestionarla desde Fluix › Reservas.</p>
</td></tr>
</table></td></tr></table></body></html>`;
}
