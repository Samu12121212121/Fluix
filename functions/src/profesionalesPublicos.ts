/**
 * profesionalesPublicos.ts — Perfil público del equipo para Explorar.
 *
 * La app de clientes necesita elegir profesional (nombre, cargo, foto), pero
 * los documentos usuarios/{uid} y empresas/{id}/empleados/{id} contienen
 * datos privados (DNI, IBAN, salario, datos_nomina…). Antes eran legibles
 * por cualquier usuario registrado.
 *
 * Estas funciones copian SOLO los campos públicos a
 *   empresas/{empresaId}/profesionales_publicos/{mismoId}
 * (lectura pública, escritura solo backend). El id es el mismo que el del
 * documento de origen, así las reservas siguen guardando el mismo empleado_id.
 */

import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";

const REGION = "europe-west1";

/** Únicos campos que se publican. */
const CAMPOS_PUBLICOS = [
  "nombre", "nombre_completo", "cargo", "puesto", "foto_url", "avatar_url",
  "bio_publica", "descripcion", "especialidades", "color", "orden",
] as const;

const ROLES_EQUIPO = ["propietario", "admin", "encargado", "staff", "empleado"];

export function perfilPublico(d: FirebaseFirestore.DocumentData, origen: "usuarios" | "empleados") {
  const p: Record<string, unknown> = { origen };
  for (const c of CAMPOS_PUBLICOS) {
    if (d[c] !== undefined && d[c] !== null) p[c] = d[c];
  }
  if (typeof d.rol === "string" && ROLES_EQUIPO.includes(d.rol)) p.rol = d.rol;
  p.activo = d.activo !== false;
  p.visible_publico = d.visible_publico !== false;
  p.actualizado = admin.firestore.FieldValue.serverTimestamp();
  return p;
}

const refPublico = (empresaId: string, id: string) => admin.firestore()
  .collection("empresas").doc(empresaId).collection("profesionales_publicos").doc(id);

/** usuarios/{uid}: empleados con cuenta (rol de equipo + empresa). */
export const sincronizarProfesionalUsuario = onDocumentWritten(
  { document: "usuarios/{uid}", region: REGION },
  async (event) => {
    const antes = event.data?.before?.data();
    const despues = event.data?.after?.data();
    const uid = event.params.uid;
    const empresaAntes = antes?.empresa_id as string | undefined;
    const empresaDespues = despues?.empresa_id as string | undefined;
    const esEquipo = !!despues && !!empresaDespues && ROLES_EQUIPO.includes(String(despues.rol));

    // Se fue de la empresa, cambió de empresa o dejó de ser del equipo
    if (empresaAntes && (empresaAntes !== empresaDespues || !esEquipo)) {
      await refPublico(empresaAntes, uid).delete().catch(() => undefined);
    }
    if (esEquipo) {
      await refPublico(empresaDespues!, uid).set(perfilPublico(despues!, "usuarios"));
    }
  }
);

/** empresas/{id}/empleados/{id}: profesionales del TPV (sin cuenta). */
export const sincronizarProfesionalEmpleado = onDocumentWritten(
  { document: "empresas/{empresaId}/empleados/{empleadoId}", region: REGION },
  async (event) => {
    const { empresaId, empleadoId } = event.params;
    const despues = event.data?.after?.data();
    if (!despues) {
      await refPublico(empresaId, empleadoId).delete().catch(() => undefined);
      return;
    }
    await refPublico(empresaId, empleadoId).set(perfilPublico(despues, "empleados"));
  }
);
