/**
 * reservas/crm.ts — Vincula una reserva con su ficha de cliente del CRM.
 *
 * - Busca por cuenta Explorar (cliente_uid), email o teléfono normalizado.
 *   NUNCA solo por nombre (dos personas pueden llamarse igual).
 * - Si no existe, la crea con un id determinista (sin duplicados aunque
 *   lleguen dos reservas a la vez).
 * - Guarda `cliente_id` en la reserva y suma la reserva una sola vez
 *   (`crm_procesada`).
 */

import * as admin from "firebase-admin";
import * as crypto from "crypto";
import { ReservaNormalizada, normalizarTelefono } from "./modelo";

export interface ResultadoCRM {
  clienteId: string;
  nuevo: boolean;
}

function idDeterminista(clave: string): string {
  return "auto_" + crypto.createHash("sha256").update(clave).digest("hex").slice(0, 24);
}

async function buscarExistente(
  col: FirebaseFirestore.CollectionReference,
  r: ReservaNormalizada
): Promise<string | null> {
  if (r.clienteUid) {
    const s = await col.where("cliente_uid", "==", r.clienteUid).limit(1).get();
    if (!s.empty) return s.docs[0].id;
  }
  if (r.email) {
    const s = await col.where("correo", "==", r.email).limit(1).get();
    if (!s.empty) return s.docs[0].id;
  }
  const tel = normalizarTelefono(r.telefono);
  if (tel.length === 9) {
    const s = await col.where("telefono_norm", "==", tel).limit(1).get();
    if (!s.empty) return s.docs[0].id;
    if (r.telefono) {
      const s2 = await col.where("telefono", "==", r.telefono).limit(1).get();
      if (!s2.empty) return s2.docs[0].id;
    }
  }
  return null;
}

/**
 * Devuelve null si la reserva no trae datos para identificar al cliente
 * (ni cuenta, ni email, ni teléfono) o si ya estaba procesada.
 */
export async function vincularReservaConCliente(
  empresaId: string,
  reservaRef: FirebaseFirestore.DocumentReference,
  r: ReservaNormalizada
): Promise<ResultadoCRM | null> {
  const db = admin.firestore();
  const col = db.collection("empresas").doc(empresaId).collection("clientes");
  const tel = normalizarTelefono(r.telefono);
  const clave = r.clienteUid ? `uid:${r.clienteUid}` : r.email ? `email:${r.email}` : tel.length === 9 ? `tel:${tel}` : null;
  if (!clave || !r.nombre) return null;

  const existente = r.clienteId ?? (await buscarExistente(col, r));

  return db.runTransaction(async (tx) => {
    const reservaSnap = await tx.get(reservaRef);
    if (!reservaSnap.exists || reservaSnap.data()?.crm_procesada === true) return null;

    const clienteRef = col.doc(existente ?? idDeterminista(clave));
    const clienteSnap = await tx.get(clienteRef);
    const ahora = admin.firestore.FieldValue.serverTimestamp();

    if (clienteSnap.exists) {
      tx.update(clienteRef, {
        numero_reservas: admin.firestore.FieldValue.increment(1),
        ultima_visita: ahora,
        ultima_reserva_id: reservaRef.id,
        ...(r.clienteUid && !clienteSnap.data()?.cliente_uid ? { cliente_uid: r.clienteUid } : {}),
      });
    } else {
      tx.set(clienteRef, {
        nombre: r.nombre,
        correo: r.email ?? "",
        telefono: r.telefono ?? "",
        telefono_norm: tel,
        ...(r.clienteUid ? { cliente_uid: r.clienteUid } : {}),
        fecha_registro: ahora,
        total_gastado: 0,
        numero_reservas: 1,
        ultima_visita: ahora,
        ultima_reserva_id: reservaRef.id,
        activo: true,
        // «automatico»: onNuevoClienteCRM no duplica el aviso (lo da notificarReserva)
        origen: "automatico",
        canal_alta: r.canal,
        etiquetas: [],
      });
    }
    tx.update(reservaRef, { cliente_id: clienteRef.id, crm_procesada: true });
    return { clienteId: clienteRef.id, nuevo: !clienteSnap.exists };
  });
}
