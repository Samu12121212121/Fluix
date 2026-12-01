/**
 * actividad.ts — Qué es «notificación» y qué es «actividad reciente».
 *
 * Notificación (campana + push): algo que viene de fuera y hay que atender.
 * Actividad (sin push, solo en «Actividad reciente»): lo que ha hecho el
 * propio negocio o es solo informativo.
 *
 * Fuente única: cualquier aviso cuyo `tipo` esté en TIPOS_ACTIVIDAD no manda
 * push (utils/notificaciones.ts) y, si se escribe en la campana, se mueve a
 * empresas/{id}/actividad_negocio (trigger moverAvisosInformativos).
 */
import * as admin from "firebase-admin";
import { onDocumentCreated } from "firebase-functions/v2/firestore";

export const TIPOS_ACTIVIDAD = new Set<string>([
  // Reservas hechas o gestionadas por el propio negocio
  "reservaConfirmada", "reserva_confirmada_negocio",
  // Clientes y ventas
  "nuevo_cliente", "nuevoCliente", "venta_directa", "ventaDirecta",
  "pago_web", "pagoWeb", "transferencia",
  // Web y marketing
  "whatsapp_click", "whatsappClick",
  // Valoraciones positivas
  "resena_positiva", "resenaPositiva", "valoracion_positiva",
  // Finanzas informativas
  "facturas_recibidas", "gastos", "precios_antiguos",
  // Resúmenes y sistema
  "resumen_semanal", "flash_slot", "flash_slot_expirado", "nueva_sugerencia",
  "promo", "info", "pack_nazari",
]);

export function esActividad(tipo: unknown): boolean {
  return typeof tipo === "string" && TIPOS_ACTIVIDAD.has(tipo);
}

/** Orígenes de pedidos/ventas creados por el propio negocio (no avisan). */
export const ORIGENES_INTERNOS = new Set<string>(["app", "tpv", "manual", "caja", "tpv_peluqueria", "tpv_tienda"]);

export async function registrarActividad(empresaId: string, a: {
  tipo: string; titulo: string; cuerpo?: string | null; modulo?: string | null;
  entidadId?: string | null; autorUid?: string | null;
}): Promise<void> {
  await admin.firestore().collection("empresas").doc(empresaId).collection("actividad_negocio").add({
    tipo: a.tipo,
    titulo: a.titulo,
    cuerpo: a.cuerpo ?? null,
    modulo: a.modulo ?? null,
    entidad_id: a.entidadId ?? null,
    autor_uid: a.autorUid ?? null,
    fecha: admin.firestore.FieldValue.serverTimestamp(),
  });
}

/** Si alguna función escribe en la campana un aviso informativo, se mueve a actividad. */
export const moverAvisosInformativos = onDocumentCreated(
  { document: "notificaciones/{empresaId}/items/{itemId}", region: "europe-west1" },
  async (event) => {
    const d = event.data?.data();
    if (!d || !esActividad(d.tipo)) return;
    await registrarActividad(event.params.empresaId, {
      tipo: String(d.tipo),
      titulo: String(d.titulo ?? ""),
      cuerpo: (d.cuerpo ?? d.mensaje ?? null) as string | null,
      modulo: (d.modulo_destino ?? null) as string | null,
      entidadId: (d.entidad_id ?? null) as string | null,
    });
    await event.data!.ref.delete();
  }
);
