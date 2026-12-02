import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";

const REGION = "europe-west1";

export const onTareaAsignada = onDocumentWritten(
  { document: "empresas/{empresaId}/tareas/{tareaId}", region: REGION },
  async (event) => {
    const change = event.data;
    if (!change) return; // Deleted or invalid

    const db = admin.firestore(); // moved here

    const before = change.before.data();
    const after = change.after.data();
    const empresaId = event.params.empresaId;
    const tareaId = event.params.tareaId;

    // Check if task exists (not deleted)
    if (!after) return;

    const asignadoAntes = before ? before.usuario_asignado_id : null;
    const asignadoDespues = after.usuario_asignado_id;

    // Si no hay asignado ahora, o es el mismo que antes, no hacer nada
    if (!asignadoDespues || asignadoAntes === asignadoDespues) {
      return;
    }
    // Te la has asignado tú: no hace falta avisarte.
    const autor = after.creado_por_id ?? after.creado_por ?? after.modificado_por ?? null;
    if (autor && autor === asignadoDespues) return;

    console.log(`📝 Tarea ${tareaId} asignada a ${asignadoDespues} en empresa ${empresaId}`);

    try {
      // 1. Obtener token del usuario asignado
      // Buscamos en 'empresas/{empresaId}/dispositivos/{usuarioId}' (según NotificacionesService)
      // O en 'usuarios/{usuarioId}'

      // Verificar que el usuario sigue perteneciendo a esta empresa
      const usuarioRef = db.collection("usuarios").doc(asignadoDespues);
      const usuarioSnap = await usuarioRef.get();
      const usuarioData = usuarioSnap.data();

      if (!usuarioData) {
        console.log(`⚠️ Usuario ${asignadoDespues} no encontrado.`);
        return;
      }

      if (usuarioData.empresa_id !== empresaId) {
        console.log(`⚠️ Usuario ${asignadoDespues} ya no pertenece a empresa ${empresaId} (empresa actual: ${usuarioData.empresa_id}). Notificación cancelada.`);
        return;
      }

      // Intentar primero en empresa/dispositivos para asegurar que está activo en esa empresa
      const dispositivoRef = db
        .collection("empresas")
        .doc(empresaId)
        .collection("dispositivos")
        .doc(asignadoDespues);

      const dispositivoSnap = await dispositivoRef.get();
      let token = dispositivoSnap.data()?.token;

      // Si no, intentar en colección global usuarios (fallback)
      if (!token) {
        token = usuarioData.token_dispositivo;
      }

      if (!token) {
        console.log(`⚠️ Usuario ${asignadoDespues} no tiene token FCM registrado.`);
        return;
      }

      // 2. Enviar notificación
      const titulo = "Nueva tarea asignada";
      const cuerpo = `Se te ha asignado: ${after.titulo || "Sin título"}`;

      const mensaje: admin.messaging.Message = {
        token: token,
        notification: {
          title: titulo,
          body: cuerpo,
        },
        data: {
          tipo: "tarea_asignada",
          empresa_id: empresaId,
          tarea_id: tareaId,
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
        android: {
          priority: "high",
          notification: {
            channelId: "fluixcrm_canal_principal",
            clickAction: "FLUTTER_NOTIFICATION_CLICK",
          },
        },
        apns: {
          payload: {
            aps: {
              alert: {
                title: titulo,
                body: cuerpo,
              },
              sound: "default",
              badge: 1,
              'mutable-content': 1,
            },
          },
          headers: {
            'apns-priority': '10',
            'apns-push-type': 'alert',
          },
        },
      };

      await admin.messaging().send(mensaje);
      console.log(`✅ Notificación push enviada a ${asignadoDespues}`);

      // Guardar en bandeja in-app (path correcto)
      const vence = after.fecha_limite?.toDate
        ? (after.fecha_limite.toDate() as Date).toLocaleDateString("es-ES")
        : null;
      const cuerpoCompleto = `${cuerpo}${vence ? ` · Vence el ${vence}` : ""}`;
      await db.collection("notificaciones").doc(empresaId).collection("items").add({
        titulo: "📌 Tarea asignada",
        cuerpo: cuerpoCompleto,
        tipo: "tareaAsignada",
        modulo_destino: "tareas",
        entidad_id: tareaId,
        empleado_id: asignadoDespues,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        leida: false,
      });
      console.log(`✅ Notificación bandeja guardada para tarea ${tareaId}`);

    } catch (error) {
      console.error("❌ Error enviando notificación de tarea:", error);
    }
  }
);
