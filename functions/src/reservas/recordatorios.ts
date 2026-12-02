/**
 * reservas/recordatorios.ts — Recordatorio 24 h antes (cron cada hora).
 *
 * Sustituye a enviarRecordatoriosCitas y recordatorioReservaCliente:
 * - Lee reservas con fecha_hora Timestamp Y con fecha_hora String ISO
 *   (formato antiguo de las webs), solo de empresas/{id}/reservas.
 * - Solo reservas CONFIRMADAS (en cualquier formato de estado).
 * - Equipo: bandeja + push a quien tiene el módulo de reservas.
 * - Cliente: cuenta Explorar → app + push; sin cuenta → email.
 */

import { onSchedule } from "firebase-functions/v2/scheduler";
import * as admin from "firebase-admin";
import { formatearFechaHora, leerReserva } from "./modelo";
import { enviarNotificacionEquipoModulo } from "../utils/notificaciones";
import { enviarNotifCliente } from "../notificaciones_cliente";
import { enviarAvisoReserva } from "../resend_service";

const REGION = "europe-west1";

async function nombreNegocio(empresaId: string): Promise<string> {
  const db = admin.firestore();
  const ns = await db.collection("negocios_publicos")
    .where("empresaIdVinculada", "==", empresaId).limit(1).get();
  if (!ns.empty) return (ns.docs[0].data().nombre as string) || "Tu negocio";
  const e = (await db.collection("empresas").doc(empresaId).get()).data() ?? {};
  return (e.nombre as string) || "Tu negocio";
}

export const recordatoriosReservas = onSchedule(
  { schedule: "every 60 minutes", region: REGION, timeZone: "Europe/Madrid", secrets: ["RESEND_API_KEY"] },
  async () => {
    const db = admin.firestore();
    const desde = new Date(Date.now() + 23 * 3600_000);
    const hasta = new Date(Date.now() + 25 * 3600_000);

    const [porTimestamp, porTexto] = await Promise.all([
      db.collectionGroup("reservas")
        .where("fecha_hora", ">=", admin.firestore.Timestamp.fromDate(desde))
        .where("fecha_hora", "<", admin.firestore.Timestamp.fromDate(hasta))
        .limit(500).get(),
      db.collectionGroup("reservas")
        .where("fecha_hora", ">=", desde.toISOString())
        .where("fecha_hora", "<", hasta.toISOString())
        .limit(500).get(),
    ]);

    const nombres = new Map<string, string>();
    let enviados = 0;

    for (const doc of [...porTimestamp.docs, ...porTexto.docs]) {
      const empresaRef = doc.ref.parent.parent;
      if (!empresaRef || empresaRef.parent.id !== "empresas") continue;
      const datos = doc.data();
      const r = leerReserva(datos);
      if (r.estado !== "confirmada") continue;

      const empresaId = empresaRef.id;
      if (!nombres.has(empresaId)) nombres.set(empresaId, await nombreNegocio(empresaId));
      const negocio = r.negocioNombre ?? nombres.get(empresaId)!;
      const fecha = formatearFechaHora(r.fechaHora);
      const marcas: Record<string, boolean> = {};

      try {
        if (datos.recordatorio_enviado !== true) {
          const titulo = "📅 Reserva mañana";
          const cuerpo = `${r.nombre || "Cliente"} — ${fecha}` +
            (r.personas ? ` · ${r.personas} pers.` : "") + (r.servicio ? ` · ${r.servicio}` : "");
          await db.collection("notificaciones").doc(empresaId).collection("items").add({
            titulo, cuerpo, tipo: "recordatorioReserva", leida: false,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
            modulo_destino: "reservas", entidad_id: doc.id,
            remitente_nombre: r.nombre || null, remitente_telefono: r.telefono, remitente_email: r.email,
          });
          await enviarNotificacionEquipoModulo(empresaId, "reservas", titulo, cuerpo,
            { tipo: "nueva_reserva", reserva_id: doc.id });
          marcas.recordatorio_enviado = true;
        }

        if (datos.recordatorio_cliente_enviado !== true) {
          if (r.clienteUid) {
            await enviarNotifCliente({
              uid: r.clienteUid,
              titulo: "🔔 Recordatorio de reserva",
              cuerpo: `Mañana tienes reserva en ${negocio}: ${fecha}`,
              tipo: "recordatorio_reserva",
              extra: { reserva_id: doc.id, empresa_id: empresaId },
            });
          } else if (r.email) {
            await enviarAvisoReserva({
              to: r.email,
              empresaNombre: negocio,
              empresaId,
              asunto: `Recordatorio: tu reserva en ${negocio} es mañana`,
              titulo: "Te esperamos mañana",
              intro: `Hola ${r.nombre || ""}, te recordamos tu reserva en ${negocio}.`,
              filas: [["Fecha", fecha], ["Servicio", r.servicio], ["Personas", r.personas]],
              pie: "Si no puedes venir, avisa al negocio para liberar la plaza.",
            });
          }
          marcas.recordatorio_cliente_enviado = true;
        }

        if (Object.keys(marcas).length) {
          await doc.ref.update(marcas);
          enviados++;
        }
      } catch (e) {
        console.error(`[recordatoriosReservas] ${doc.ref.path}`, e);
      }
    }
    console.log(`[recordatoriosReservas] ${enviados} reservas recordadas`);
  }
);
