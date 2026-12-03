/**
 * Licencia del TPV por pantallas abiertas a la vez (Cloud Functions callable).
 *
 *  - abrirPantallaTpv:        ocupa una plaza para este dispositivo (o la renueva).
 *  - latidoPantallaTpv:       la app lo llama cada minuto mientras el TPV está abierto.
 *  - cerrarPantallaTpv:       libera la plaza al salir del TPV.
 *  - cerrarOtrasPantallasTpv: el titular/encargado echa a las demás pantallas.
 *
 * Datos: empresas/{id}/tpv_pantallas/{pantallaId}. Las reglas no dejan que la
 * app los escriba: solo estas funciones (Admin SDK).
 */
import * as admin from "firebase-admin";
import { onCall, HttpsError, CallableRequest } from "firebase-functions/v2/https";
import { verificarEncargadoEmpresa } from "../utils/authGuard";
import {
  Pantalla, decidirApertura, estaActiva, limitePantallas, pantallaIdValido, pantallasParaLimpiar,
} from "./pantallasLogica";

const REGION = "europe-west1";
const db = admin.firestore();

interface Entrada {
  empresaId: string;
  pantallaId: string;
  dispositivo: string;
}

function leerEntrada(request: CallableRequest): Entrada {
  const d = (request.data ?? {}) as Record<string, unknown>;
  const empresaId = typeof d.empresaId === "string" ? d.empresaId.trim() : "";
  if (!empresaId || empresaId.includes("/")) {
    throw new HttpsError("invalid-argument", "empresaId requerido.");
  }
  if (!pantallaIdValido(d.pantallaId)) {
    throw new HttpsError("invalid-argument", "pantallaId no válido.");
  }
  const dispositivo = typeof d.dispositivo === "string" ? d.dispositivo.slice(0, 80) : "";
  return { empresaId, pantallaId: d.pantallaId, dispositivo };
}

function aPantalla(doc: FirebaseFirestore.DocumentSnapshot): Pantalla {
  const x = doc.data() ?? {};
  const ts = x.ultimo_latido as admin.firestore.Timestamp | undefined;
  return {
    id: doc.id,
    uid: x.uid as string | undefined,
    nombre_usuario: x.nombre_usuario as string | undefined,
    dispositivo: x.dispositivo as string | undefined,
    ultimo_latido: ts && typeof ts.toDate === "function" ? ts.toDate() : null,
    cerrada: x.cerrada === true,
  };
}

const resumen = (p: Pantalla) => ({
  id: p.id,
  usuario: p.nombre_usuario ?? "",
  dispositivo: p.dispositivo ?? "",
  ultimoLatido: p.ultimo_latido ? p.ultimo_latido.toISOString() : null,
});

/** Ocupa (o renueva) la plaza. `forzar` = el usuario pidió reabrir una pantalla cerrada a distancia. */
async function ocuparPlaza(
  uid: string,
  e: Entrada,
  opciones: { forzar: boolean }
) {
  const empresaRef = db.collection("empresas").doc(e.empresaId);
  const pantallasCol = empresaRef.collection("tpv_pantallas");
  const usuario = (await db.collection("usuarios").doc(uid).get()).data() ?? {};
  const esPlataforma = usuario.es_plataforma_admin === true;
  const nombreUsuario = String(usuario.nombre ?? usuario.correo ?? "");

  return db.runTransaction(async (tx) => {
    const [suscSnap, pantallasSnap] = await Promise.all([
      tx.get(empresaRef.collection("suscripcion").doc("actual")),
      tx.get(pantallasCol),
    ]);
    const ahora = new Date();
    const pantallas = pantallasSnap.docs.map(aPantalla);
    const propia = pantallas.find((p) => p.id === e.pantallaId);

    // Cerrada a distancia: el latido no la reabre; solo un «Abrir» explícito.
    if (propia?.cerrada && !opciones.forzar) {
      return { ok: false as const, motivo: "cerrada" as const };
    }

    // La plataforma (dueño de Fluix) entra a cualquier TPV sin ocupar plaza.
    if (esPlataforma) {
      return { ok: true as const, limite: limitePantallas(suscSnap.data()), plataforma: true };
    }

    const limite = limitePantallas(suscSnap.data());
    const decision = decidirApertura(pantallas, e.pantallaId, limite, ahora);
    if (!decision.ok) {
      return {
        ok: false as const,
        motivo: decision.motivo,
        limite: decision.limite,
        abiertas: decision.abiertas.map(resumen),
      };
    }

    const marca = admin.firestore.Timestamp.fromDate(ahora);
    tx.set(pantallasCol.doc(e.pantallaId), {
      uid,
      nombre_usuario: nombreUsuario,
      dispositivo: e.dispositivo,
      ultimo_latido: marca,
      cerrada: false,
      ...(decision.reutiliza ? {} : { abierta_en: marca }),
    }, { merge: true });
    for (const id of pantallasParaLimpiar(pantallas, ahora)) {
      if (id !== e.pantallaId) tx.delete(pantallasCol.doc(id));
    }
    const ocupadas = pantallas.filter((p) => p.id !== e.pantallaId && estaActiva(p, ahora)).length + 1;
    return { ok: true as const, limite, ocupadas };
  });
}

export const abrirPantallaTpv = onCall({ region: REGION }, async (request) => {
  const e = leerEntrada(request);
  const uid = await verificarEncargadoEmpresa(request, e.empresaId);
  return ocuparPlaza(uid, e, { forzar: true });
});

export const latidoPantallaTpv = onCall({ region: REGION }, async (request) => {
  const e = leerEntrada(request);
  const uid = await verificarEncargadoEmpresa(request, e.empresaId);
  return ocuparPlaza(uid, e, { forzar: false });
});

export const cerrarPantallaTpv = onCall({ region: REGION }, async (request) => {
  const e = leerEntrada(request);
  await verificarEncargadoEmpresa(request, e.empresaId);
  await db.doc(`empresas/${e.empresaId}/tpv_pantallas/${e.pantallaId}`).delete();
  return { ok: true };
});

export const cerrarOtrasPantallasTpv = onCall({ region: REGION }, async (request) => {
  const e = leerEntrada(request);
  const uid = await verificarEncargadoEmpresa(request, e.empresaId);
  const col = db.collection(`empresas/${e.empresaId}/tpv_pantallas`);
  const snap = await col.get();
  const ahora = admin.firestore.Timestamp.now();
  const batch = db.batch();
  let cerradas = 0;
  for (const d of snap.docs) {
    if (d.id === e.pantallaId || d.data().cerrada === true) continue;
    batch.set(d.ref, { cerrada: true, cerrada_en: ahora, cerrada_por: uid }, { merge: true });
    cerradas++;
  }
  await batch.commit();
  return { ok: true, cerradas };
});
