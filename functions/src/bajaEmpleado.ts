import * as admin from "firebase-admin";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";

const REGION = "europe-west1";

/**
 * T08 (docs/PLAN_CORRECCIONES.md): la baja en la app solo marcaba
 * activo:false / acceso_bloqueado en usuarios/{uid}; la cuenta seguía activa,
 * las sesiones abiertas seguían valiendo y el PIN del kiosco seguía fichando.
 *
 * Al pasar a baja: desactiva la cuenta de Auth, revoca sus sesiones y desactiva
 * su PIN de fichaje. Al revertir la baja: reactiva la cuenta y el PIN.
 */
export const aplicarBajaEmpleado = onDocumentUpdated(
  { document: "usuarios/{uid}", region: REGION },
  async (event) => {
    const antes = event.data?.before.data();
    const despues = event.data?.after.data();
    if (!antes || !despues) return;
    if (despues.es_plataforma_admin === true) return;

    const bloqueado = (d: FirebaseFirestore.DocumentData) =>
      d.activo === false || d.acceso_bloqueado === true;
    const eraBloqueado = bloqueado(antes);
    const esBloqueado = bloqueado(despues);
    if (eraBloqueado === esBloqueado) return;

    const uid = event.params.uid;
    const empresaId = (despues.empresa_id as string) || "";

    try {
      await admin.auth().updateUser(uid, { disabled: esBloqueado });
      if (esBloqueado) await admin.auth().revokeRefreshTokens(uid);
    } catch (e: any) {
      // Fichas sin cuenta (es_solo_ficha) no existen en Auth.
      if (e?.code !== "auth/user-not-found") {
        console.error(`[aplicarBajaEmpleado] Auth uid=${uid}`, e);
      }
    }

    if (empresaId) {
      const pinRef = admin.firestore()
        .doc(`empresas/${empresaId}/empleados_fichaje/${uid}`);
      const pin = await pinRef.get();
      if (pin.exists) {
        await pinRef.update({
          activo: !esBloqueado,
          actualizado_at: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    }
    console.log(`[aplicarBajaEmpleado] uid=${uid} ${esBloqueado ? "desactivado" : "reactivado"}`);
  }
);
