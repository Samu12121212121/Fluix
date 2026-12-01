import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { verificarAuthReal } from "./utils/authGuard";

const REGION = "europe-west1";
const ESPERA_CHECKIN_MS = 2 * 60 * 60 * 1000; // 2 h, como en TarjetaSelloModel

/**
 * T12 (docs/PLAN_CORRECCIONES.md): el check-in y el canje se hacían desde la
 * app escribiendo directamente la tarjeta del cliente, así que el cliente podía
 * ponerse los sellos y recompensas que quisiera; y el canje (escrito por el
 * negocio en la tarjeta de otro usuario) fallaba siempre por las reglas.
 */
export const registrarCheckinFidelizacion = onCall({ region: REGION }, async (request) => {
  const uid = verificarAuthReal(request);
  const { negocioId, programaId } = (request.data ?? {}) as { negocioId?: string; programaId?: string };
  if (!negocioId || !programaId) throw new HttpsError("invalid-argument", "negocioId y programaId requeridos");

  const db = admin.firestore();
  const negocioRef = db.collection("negocios_publicos").doc(negocioId);
  const [negocioSnap, programaSnap, userSnap] = await Promise.all([
    negocioRef.get(),
    negocioRef.collection("programa_fidelizacion").doc(programaId).get(),
    db.collection("usuarios").doc(uid).get(),
  ]);
  const programa = programaSnap.data();
  if (!negocioSnap.exists || !programa || programa.activo !== true) {
    return { exito: false, mensaje: "Programa no disponible", recompensaDesbloqueada: false, recompensa: null };
  }
  const sellosParaRecompensa = Number(programa.sellos_para_recompensa ?? 8) || 8;
  const recompensas = (programa.recompensas as Array<Record<string, any>> | undefined) ?? [];
  const negocio = negocioSnap.data() ?? {};
  const user = userSnap.data() ?? {};
  const tarjetaRef = db.collection("usuarios").doc(uid).collection("tarjetas_sellos").doc(negocioId);

  return db.runTransaction(async (tx) => {
    const tarjetaSnap = await tx.get(tarjetaRef);
    const tarjeta = tarjetaSnap.data();
    const ultimo = (tarjeta?.ultimo_checkin as admin.firestore.Timestamp | undefined)?.toMillis() ?? 0;
    const espera = ESPERA_CHECKIN_MS - (Date.now() - ultimo);
    if (tarjeta && espera > 0) {
      return { exito: false, mensaje: `Espera ${Math.ceil(espera / 60000)} minutos`,
        recompensaDesbloqueada: false, recompensa: null };
    }

    const sellosAntes = Number(tarjeta?.sellos_actuales ?? 0);
    const sellosDespues = sellosAntes + 1;
    const ciclo = sellosDespues % sellosParaRecompensa;
    const sellosActualesNuevos = ciclo === 0 ? sellosParaRecompensa : ciclo;
    let recompensasDesbloqueadas = (tarjeta?.recompensas_desbloqueadas as any[] | undefined) ?? [];
    let recompensa: Record<string, any> | null = null;
    const desbloqueada = sellosDespues % sellosParaRecompensa === 0;
    if (desbloqueada) {
      // Misma lógica que ProgramaFidelizacionModel.obtenerRecompensaPorSellos
      recompensa = [...recompensas]
        .sort((a, b) => Number(b.sellos_necesarios ?? 1) - Number(a.sellos_necesarios ?? 1))
        .find((r) => sellosParaRecompensa >= Number(r.sellos_necesarios ?? 1)) ?? null;
      if (recompensa) {
        recompensasDesbloqueadas = [...recompensasDesbloqueadas, {
          recompensa_id: recompensa.id ?? "", titulo: recompensa.titulo ?? "",
          estado: "disponible", desbloqueada_at: admin.firestore.Timestamp.now(),
        }];
      }
    }

    tx.set(tarjetaRef, {
      negocio_id: negocioId,
      negocio_nombre: negocio.nombre ?? "Negocio",
      ...(negocio.foto_url ? { negocio_foto: negocio.foto_url } : {}),
      programa_id: programaId,
      sellos_actuales: sellosActualesNuevos,
      sellos_totales_historico: Number(tarjeta?.sellos_totales_historico ?? 0) + 1,
      recompensas_desbloqueadas: recompensasDesbloqueadas,
      ultimo_checkin: admin.firestore.FieldValue.serverTimestamp(),
      actualizado_at: admin.firestore.FieldValue.serverTimestamp(),
      ...(tarjeta ? {} : { creado_at: admin.firestore.FieldValue.serverTimestamp() }),
    }, { merge: true });

    tx.set(negocioRef.collection("checkins").doc(), {
      negocio_id: negocioId, cliente_id: uid,
      cliente_nombre: user.nombre ?? request.auth?.token?.name ?? "Cliente",
      ...(user.foto_url ? { cliente_foto: user.foto_url } : {}),
      sellos_antes: sellosAntes, sellos_despues: sellosDespues,
      recompensa_desbloqueada: desbloqueada && !!recompensa,
      ...(recompensa ? { recompensa_id: recompensa.id ?? "", recompensa_titulo: recompensa.titulo ?? "" } : {}),
      creado_at: admin.firestore.FieldValue.serverTimestamp(),
    });

    const restantes = sellosParaRecompensa - sellosActualesNuevos;
    return {
      exito: true,
      mensaje: desbloqueada ? "¡Recompensa desbloqueada! 🎉" : `¡+1 sello! Te faltan ${restantes}`,
      recompensaDesbloqueada: desbloqueada && !!recompensa,
      recompensa,
    };
  });
});

export const confirmarCanjeFidelizacion = onCall({ region: REGION }, async (request) => {
  const uid = verificarAuthReal(request);
  const { negocioId, qrId } = (request.data ?? {}) as { negocioId?: string; qrId?: string };
  if (!negocioId || !qrId) throw new HttpsError("invalid-argument", "negocioId y qrId requeridos");

  const db = admin.firestore();
  const [negocioSnap, userSnap] = await Promise.all([
    db.collection("negocios_publicos").doc(negocioId).get(),
    db.collection("usuarios").doc(uid).get(),
  ]);
  const u = userSnap.data() ?? {};
  const empresaNegocio = negocioSnap.data()?.empresaIdVinculada as string | undefined;
  const esPersonal = !!empresaNegocio && u.activo !== false &&
    (u.empresa_id === empresaNegocio || ((u.empresa_ids as string[] | undefined) ?? []).includes(empresaNegocio)) &&
    ["admin", "propietario", "staff"].includes(String(u.rol ?? ""));
  if (!esPersonal && u.es_plataforma_admin !== true) {
    throw new HttpsError("permission-denied", "Solo el personal del negocio puede confirmar canjes");
  }

  const qrRef = db.collection("negocios_publicos").doc(negocioId).collection("qr_canjes").doc(qrId);
  return db.runTransaction(async (tx) => {
    // Todas las lecturas antes de las escrituras (antes se leía después de escribir).
    const qrSnap = await tx.get(qrRef);
    const qr = qrSnap.data();
    if (!qr) return { exito: false, mensaje: "QR no encontrado" };
    if (qr.estado === "canjeado") return { exito: false, mensaje: "Ya canjeado" };
    const expira = (qr.expira_at as admin.firestore.Timestamp | undefined)?.toMillis() ?? 0;
    if (qr.estado !== "pendiente" || expira < Date.now()) return { exito: false, mensaje: "QR expirado" };

    const tarjetaRef = db.collection("usuarios").doc(String(qr.cliente_id))
      .collection("tarjetas_sellos").doc(negocioId);
    const tarjetaSnap = await tx.get(tarjetaRef);
    const lista = (tarjetaSnap.data()?.recompensas_desbloqueadas as any[] | undefined) ?? [];
    const idx = lista.findIndex((r) => r.recompensa_id === qr.recompensa_id && r.estado === "disponible");
    if (idx < 0) return { exito: false, mensaje: "La recompensa no está disponible" };

    lista[idx] = { ...lista[idx], estado: "canjeada",
      canjeada_at: admin.firestore.Timestamp.now(), qr_canje_id: qrId };
    tx.update(qrRef, { estado: "canjeado",
      canjeado_at: admin.firestore.FieldValue.serverTimestamp(), canjeado_por_uid: uid });
    tx.update(tarjetaRef, { recompensas_desbloqueadas: lista,
      actualizado_at: admin.firestore.FieldValue.serverTimestamp() });
    return { exito: true, mensaje: "¡Canje confirmado!" };
  });
});
