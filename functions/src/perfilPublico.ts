import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";

const REGION = "europe-west1";
const ROLES_PROFESIONALES = ["staff", "admin", "propietario"];

/**
 * T06 (docs/PLAN_CORRECCIONES.md): copia los datos públicos de cada profesional
 * a empresas/{empresaId}/profesionales_publicos/{uid}, que la app de clientes
 * puede leer sin acceder a usuarios/{uid} (DNI, IBAN, nómina…).
 * Se borra la copia si el usuario deja de estar activo, cambia de empresa o
 * deja de ser profesional.
 */
export const sincronizarPerfilPublico = onDocumentWritten(
  { document: "usuarios/{uid}", region: REGION },
  async (event) => {
    const uid = event.params.uid;
    const antes = event.data?.before.data();
    const despues = event.data?.after.data();
    const db = admin.firestore();

    const empresaAntes = (antes?.empresa_id as string | undefined) || "";
    const empresaDespues = (despues?.empresa_id as string | undefined) || "";
    const publicable = !!despues && !!empresaDespues
      && despues.activo !== false
      && despues.es_solo_ficha !== true
      && ROLES_PROFESIONALES.includes(String(despues.rol ?? ""));

    const batch = db.batch();
    if (empresaAntes && (empresaAntes !== empresaDespues || !publicable)) {
      batch.delete(db.doc(`empresas/${empresaAntes}/profesionales_publicos/${uid}`));
    }
    if (publicable) {
      batch.set(db.doc(`empresas/${empresaDespues}/profesionales_publicos/${uid}`), {
        nombre: despues!.nombre ?? "",
        foto_url: despues!.foto_url ?? despues!.avatar_url ?? null,
        cargo: despues!.cargo ?? despues!.puesto ?? "",
        rol: despues!.rol ?? "staff",
        activo: true,
        actualizado_at: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
);
