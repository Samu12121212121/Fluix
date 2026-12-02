/**
 * reservas/notificarReserva.ts — CANAL ÚNICO de avisos de reservas.
 *
 * Un solo trigger sobre empresas/{empresaId}/reservas/{reservaId} decide qué
 * avisar y a quién, venga la reserva de la web, de Explorar, de WhatsApp, del
 * teléfono o del TPV. Sustituye a: onNuevaReserva, onNuevaReservaEmail,
 * onNuevaNotificacionReserva, onReservaConfirmada, onReservaCancelada,
 * onReservaEstadoCambiadoEmail, onReservaConfirmadaCliente,
 * onReservaCanceladaCliente, onReservaCreatedCRM, onReservaCRM,
 * onReservaCompletadaValoracion y onJuanitaReservaEstadoCambiado.
 *
 *   Evento      Negocio                                Cliente
 *   ─────────   ────────────────────────────────────   ──────────────────────────
 *   nueva       bandeja + push (módulo reservas)        acuse «solicitud recibida»
 *               + email con Aceptar/Rechazar            o «confirmada» si es automática
 *   confirmada  bandeja                                 confirmación (+ mensaje)
 *   cancelada   bandeja + push                          cancelación (+ motivo)
 *   completada  —                                       solicitud de valoración (cron)
 *
 *   Cliente con cuenta Explorar (cliente_uid) → «Mis notificaciones» + push.
 *   Cliente sin cuenta (web, teléfono…)      → email.
 *   Reservas creadas por el propio negocio (manual/TPV) no generan acuse ni
 *   push de «nueva», solo la entrada en la bandeja.
 *
 * Idempotente: guarda el id del evento procesado (`notif_evento_id`), así los
 * reintentos de Cloud Functions no duplican avisos.
 */

import { onDocumentWritten } from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";
import {
  CanalReserva, ETIQUETA_CANAL, EventoReserva, ReservaNormalizada,
  detectarEvento, formatearFechaHora, leerReserva,
} from "./modelo";
import { vincularReservaConCliente } from "./crm";
import { enviarNotificacionEquipoModulo } from "../utils/notificaciones";
import { enviarNotifCliente } from "../notificaciones_cliente";
import { registrarEnvioEmail, resultadoDeError } from "../utils/saludEnvios";
import type { EmailResult } from "../resend_service";
import {
  enviarAvisoReserva, enviarCancelacionReserva, enviarConfirmacionReserva,
} from "../resend_service";
import {
  RESERVAS_TOKEN_SECRET, enlacesGestionReserva, htmlEmailNuevaReservaNegocio,
} from "../notificacionesReservas";

const REGION = "europe-west1";

/** Canales en los que la reserva la mete el propio negocio. */
const CANALES_INTERNOS: CanalReserva[] = ["manual", "tpv"];

interface DatosNegocio {
  nombre: string;
  emailNotificaciones: string | null;
}

async function datosNegocio(empresaId: string): Promise<DatosNegocio> {
  const db = admin.firestore();
  const [ns, empSnap, propSnap] = await Promise.all([
    db.collection("negocios_publicos").where("empresaIdVinculada", "==", empresaId).limit(1).get(),
    db.collection("empresas").doc(empresaId).get(),
    db.collection("empresas").doc(empresaId).collection("configuracion").doc("propietario").get(),
  ]);
  const negocio = ns.empty ? {} : ns.docs[0].data();
  const emp = empSnap.data() ?? {};
  const prop = propSnap.data() ?? {};
  // «Correo para reservas» de Ajustes del propietario (si no lo ha desactivado)
  const correoAjustes = prop.enviar_email_reservas !== false ? (prop.correo_reservas as string) : "";
  return {
    nombre: (negocio.nombre as string) || (emp.nombre as string) ||
      (emp.nombre_empresa as string) || "Tu negocio",
    emailNotificaciones: correoAjustes || (negocio.emailNotificaciones as string) ||
      (emp.email_notificaciones as string) || null,
  };
}

function resumen(r: ReservaNormalizada, fecha: string): string {
  return [
    r.nombre || "Cliente",
    r.telefono,
    r.personas ? `${r.personas} pers.` : null,
    r.zona,
  ].filter(Boolean).join(" · ") +
    ` — ${fecha}` +
    (r.servicio ? ` · ${r.servicio}` : "") +
    (r.alergenos ? ` · ⚠️ Alérgenos: ${r.alergenos}` : "");
}

async function bandejaNegocio(
  empresaId: string, reservaId: string, r: ReservaNormalizada,
  tipo: string, titulo: string, cuerpo: string
): Promise<void> {
  await admin.firestore().collection("notificaciones").doc(empresaId).collection("items").add({
    titulo,
    cuerpo,
    tipo,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
    leida: false,
    modulo_destino: "reservas",
    entidad_id: reservaId,
    canal: r.canal,
    remitente_nombre: r.nombre || null,
    remitente_telefono: r.telefono,
    remitente_email: r.email,
    personas: r.personas,
    ubicacion: r.zona,
    alergenos: !!r.alergenos,
    alergenos_detalle: r.alergenos,
  });
}

/**
 * Actividad reciente del negocio (sin push ni campana): lo que ha hecho el
 * propio negocio o lo que es solo informativo.
 */
async function actividadNegocio(
  empresaId: string, reservaId: string, r: ReservaNormalizada,
  tipo: string, titulo: string, cuerpo: string
): Promise<void> {
  await admin.firestore().collection("empresas").doc(empresaId).collection("actividad_negocio").add({
    tipo,
    titulo,
    cuerpo,
    modulo: "reservas",
    entidad_id: reservaId,
    canal: r.canal,
    fecha: admin.firestore.FieldValue.serverTimestamp(),
  });
}

/** Avisa al cliente por el canal que le corresponde (cuenta → app; si no → email). */
/** Prefijo de los campos de estado del email al cliente, el mismo que revisa
 *  el informe de salud diario (emailConfirmacionEnviado, emailCancelacionEnviado…). */
export function campoEmailCliente(tipo: string): string {
  if (tipo === "reserva_confirmada") return "emailConfirmacion";
  if (tipo === "reserva_cancelada") return "emailCancelacion";
  return "emailAvisoCliente";
}

async function avisarCliente(opts: {
  r: ReservaNormalizada;
  empresaId: string;
  reservaId: string;
  tipo: string;
  titulo: string;
  cuerpo: string;
  email: () => Promise<EmailResult>;
  ref?: FirebaseFirestore.DocumentReference;
}): Promise<void> {
  const { r } = opts;
  if (r.clienteUid) {
    // Cliente de la app: se le avisa por push, no por email. Se deja marcado
    // para que el informe de salud no lo cuente como «sin email».
    await opts.ref?.update({ clienteNotificadoPush: true }).catch(() => undefined);
    await enviarNotifCliente({
      uid: r.clienteUid,
      titulo: opts.titulo,
      cuerpo: opts.cuerpo,
      tipo: opts.tipo,
      extra: { reserva_id: opts.reservaId, empresa_id: opts.empresaId },
    });
    return;
  }
  if (r.email) {
    // Antes no se miraba el resultado: un email rechazado por Resend pasaba
    // por enviado. Ahora queda registrado (informe diario y campo en la reserva).
    const resultado = await opts.email().catch(resultadoDeError);
    await registrarEnvioEmail({
      funcion: "notificarReserva", tipo: opts.tipo, destinatario: r.email,
      resultado, empresaId: opts.empresaId, ref: opts.ref, campo: campoEmailCliente(opts.tipo),
    });
  }
}

async function procesar(
  evento: EventoReserva, empresaId: string, reservaId: string,
  ref: FirebaseFirestore.DocumentReference, r: ReservaNormalizada
): Promise<void> {
  const negocio = await datosNegocio(empresaId);
  const fecha = formatearFechaHora(r.fechaHora);
  const externa = !CANALES_INTERNOS.includes(r.canal);
  const nombreNegocio = r.negocioNombre ?? negocio.nombre;
  const emailConfirmacion = () => enviarConfirmacionReserva({
    to: r.email!,
    clienteNombre: r.nombre || "Cliente",
    empresaNombre: nombreNegocio,
    fechaHora: fecha,
    personas: r.personas ?? undefined,
    servicio: r.servicio ?? undefined,
    zona: r.zona ?? undefined,
    notas: r.mensajeNegocio ?? undefined,
    empresaId,
  });

  switch (evento) {
    case "nueva": {
      const auto = r.estado === "confirmada";
      const titulo = `📅 Nueva reserva · ${ETIQUETA_CANAL[r.canal]}${auto ? " (confirmada)" : ""}`;
      if (!externa) {
        // La ha creado el propio negocio: solo actividad, sin avisos.
        await actividadNegocio(empresaId, reservaId, r, "reservaNueva", titulo, resumen(r, fecha));
        break;
      }
      await bandejaNegocio(empresaId, reservaId, r, "reservaNueva", titulo, resumen(r, fecha));

      await enviarNotificacionEquipoModulo(empresaId, "reservas", titulo, resumen(r, fecha),
        { tipo: "nueva_reserva", reserva_id: reservaId, canal: r.canal });

      if (negocio.emailNotificaciones) {
        const avisoNegocio = await enviarAvisoReserva({
          to: negocio.emailNotificaciones,
          empresaNombre: nombreNegocio,
          // Al negocio: si responde, le contesta al cliente.
          replyTo: r.email ?? null,
          asunto: `📅 Nueva reserva de ${r.nombre || "un cliente"} — ${fecha}`,
          titulo: "", intro: "", filas: [],
          htmlCompleto: htmlEmailNuevaReservaNegocio({
            negocioNombre: nombreNegocio,
            canalLabel: ETIQUETA_CANAL[r.canal],
            r,
            fechaHora: fecha,
            enlaces: auto ? undefined : enlacesGestionReserva(reservaId, empresaId),
          }),
        }).catch(resultadoDeError);
        await registrarEnvioEmail({
          funcion: "notificarReserva", tipo: "aviso_nueva_reserva",
          destinatario: negocio.emailNotificaciones, resultado: avisoNegocio,
          empresaId, ref, campo: "emailAvisoNegocio",
        });
      }

      if (auto) {
        await avisarCliente({ r, empresaId, reservaId, ref, tipo: "reserva_confirmada",
          titulo: "✅ Reserva confirmada",
          cuerpo: `Tu reserva en ${nombreNegocio} está confirmada — ${fecha}`,
          email: emailConfirmacion });
        await vincularReservaConCliente(empresaId, ref, r);
      } else {
        await avisarCliente({ r, empresaId, reservaId, ref, tipo: "reserva_pendiente",
          titulo: "📨 Solicitud de reserva enviada",
          cuerpo: `${nombreNegocio} ha recibido tu solicitud para el ${fecha}. Te avisaremos cuando la confirme.`,
          email: () => enviarAvisoReserva({
            to: r.email!,
            empresaNombre: nombreNegocio,
            empresaId,
            asunto: `Hemos recibido tu solicitud — ${nombreNegocio}`,
            titulo: "Solicitud de reserva recibida",
            intro: `Hola ${r.nombre || ""}, ${nombreNegocio} ha recibido tu solicitud. ` +
              "Te enviaremos otro email cuando la confirme.",
            filas: [["Fecha", fecha], ["Servicio", r.servicio], ["Personas", r.personas]],
          }) });
      }
      break;
    }

    case "confirmada": {
      // La confirma siempre el negocio (app o enlace del email): no se le
      // notifica a sí mismo; queda en la actividad.
      await actividadNegocio(empresaId, reservaId, r, "reservaConfirmada",
        "✅ Reserva confirmada", resumen(r, fecha));
      await avisarCliente({ r, empresaId, reservaId, ref, tipo: "reserva_confirmada",
        titulo: "✅ Reserva confirmada",
        cuerpo: `Tu reserva en ${nombreNegocio} está confirmada — ${fecha}` +
          (r.mensajeNegocio ? `. ${r.mensajeNegocio}` : ""),
        email: emailConfirmacion });
      const crm = await vincularReservaConCliente(empresaId, ref, r);
      if (crm?.nuevo) {
        const t = "👤 Nuevo cliente";
        const c = `${r.nombre} se ha añadido a Clientes desde una reserva (${ETIQUETA_CANAL[r.canal]})`;
        await admin.firestore().collection("empresas").doc(empresaId).collection("actividad_negocio").add({
          tipo: "nuevo_cliente", titulo: t, cuerpo: c, modulo: "clientes",
          entidad_id: crm.clienteId, fecha: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      break;
    }

    case "cancelada": {
      const porCliente = r.canceladaPor === "cliente";
      const titulo = porCliente ? "❌ Cancelada por el cliente" : "❌ Reserva cancelada";
      const cuerpo = resumen(r, fecha) + (porCliente && r.motivoCancelacion ? ` · Motivo: ${r.motivoCancelacion}` : "");
      if (porCliente) {
        // La ha cancelado el cliente: aviso al negocio (campana + push).
        await bandejaNegocio(empresaId, reservaId, r, "reservaCancelada", titulo, cuerpo);
        await enviarNotificacionEquipoModulo(empresaId, "reservas", titulo, cuerpo,
          { tipo: "reserva_cancelada", reserva_id: reservaId });
        break; // el cliente ya lo sabe: lo ha hecho él
      }
      // La ha cancelado el negocio: actividad para él y aviso al cliente.
      await actividadNegocio(empresaId, reservaId, r, "reservaCancelada", titulo, cuerpo);
      await avisarCliente({ r, empresaId, reservaId, ref, tipo: "reserva_cancelada",
        titulo,
        cuerpo: `Tu reserva en ${nombreNegocio} del ${fecha} ha sido cancelada` +
          (r.motivoCancelacion ? `. Motivo: ${r.motivoCancelacion}` : ""),
        email: () => enviarCancelacionReserva({
          to: r.email!,
          clienteNombre: r.nombre || "Cliente",
          empresaNombre: nombreNegocio,
          fechaHora: fecha,
          personas: r.personas ?? undefined,
          servicio: r.servicio ?? undefined,
          motivoCancelacion: r.motivoCancelacion ?? "Sin motivo especificado",
          empresaId,
        }) });
      break;
    }

    case "completada": {
      // La solicitud de valoración la envía procesarSolicitudesValoracion (cron, +2 h)
      if (r.clienteUid) {
        await ref.update({
          solicitud_valoracion_pendiente: true,
          fecha_completada: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      await vincularReservaConCliente(empresaId, ref, r);
      break;
    }

    case "no_asistio":
      break;
  }
}

export const notificarReserva = onDocumentWritten(
  {
    document: "empresas/{empresaId}/reservas/{reservaId}",
    region: REGION,
    secrets: ["RESEND_API_KEY", RESERVAS_TOKEN_SECRET],
    retry: false,
  },
  async (event) => {
    const antes = event.data?.before?.data();
    const despues = event.data?.after?.data();
    const evento = detectarEvento(antes, despues);
    if (!evento) return;

    const { empresaId, reservaId } = event.params;
    const ref = event.data!.after.ref;

    // Idempotencia frente a reintentos del mismo evento
    const db = admin.firestore();
    const primeraVez = await db.runTransaction(async (tx) => {
      const s = await tx.get(ref);
      if (!s.exists || s.get("notif_evento_id") === event.id) return false;
      tx.update(ref, { notif_evento_id: event.id, canal: leerReserva(s.data()!).canal });
      return true;
    });
    if (!primeraVez) return;

    // Reservas que NO entraron por la puerta única (scripts web antiguos
    // pegados en webs de clientes): se registran para saber qué webs faltan
    // por actualizar antes de cerrar la escritura directa en Firestore.
    if (evento === "nueva" && !despues!.entrada_via && leerReserva(despues!).canal === "web") {
      await db.collection("plataforma").doc("reservas_legado")
        .collection("empresas").doc(empresaId).set({
          total: admin.firestore.FieldValue.increment(1),
          ultima: admin.firestore.FieldValue.serverTimestamp(),
          ultimo_origen: String(despues!.origen ?? ""),
          ultima_reserva_id: reservaId,
        }, { merge: true }).catch(() => undefined);
    }

    try {
      await procesar(evento, empresaId, reservaId, ref, leerReserva(despues!));
    } catch (e) {
      console.error(`[notificarReserva] ${evento} ${empresaId}/${reservaId}`, e);
    }
  }
);
