/**
 * inventario_suscripciones.js
 * ─────────────────────────────────────────────────────────────────
 * Fase 3 (sección 19 de docs/ARQUITECTURA_FLUIX.md). SOLO LECTURA.
 * Lista todas las empresas con su estado de suscripción y marca cuáles
 * se quedarían FUERA al encender el bloqueo por falta de pago.
 *
 * USO:
 *   node scripts/inventario_suscripciones.js            # tabla en pantalla
 *   node scripts/inventario_suscripciones.js --csv      # CSV (redirige a un archivo)
 *
 * Requisitos: credentials.json en la raíz (Service Account) y functions/node_modules.
 * Criterio (igual que las reglas y la app): estado ACTIVA/PRUEBA y
 * «pagado hasta» (fecha_fin) + 7 días de gracia; las cuentas es_demo pasan.
 */

const admin = require("../functions/node_modules/firebase-admin");
const path = require("path");

admin.initializeApp({
  credential: admin.credential.cert(require(path.join(__dirname, "..", "credentials.json"))),
});
const db = admin.firestore();
const GRACIA_MS = 7 * 24 * 3600 * 1000;

function veredicto(s, ahora) {
  if (!s) return ["BLOQUEADA", "sin suscripcion/actual"];
  if (s.es_demo === true) return ["pasa", "es_demo"];
  const estado = s.estado || "";
  if (!["ACTIVA", "PRUEBA"].includes(estado)) return ["BLOQUEADA", `estado ${estado || "vacío"}`];
  const fin = s.fecha_fin && s.fecha_fin.toDate ? s.fecha_fin.toDate() : null;
  if (!fin) return ["BLOQUEADA", "sin fecha_fin (pagado hasta)"];
  if (ahora.getTime() > fin.getTime() + GRACIA_MS) return ["BLOQUEADA", "pagado hasta vencido"];
  return ["pasa", ahora > fin ? "en periodo de gracia" : "al día"];
}

(async () => {
  const csv = process.argv.includes("--csv");
  const ahora = new Date();
  const empresas = await db.collection("empresas").get();
  const filas = [];
  for (const e of empresas.docs) {
    const susc = (await e.ref.collection("suscripcion").doc("actual").get()).data();
    const [res, motivo] = veredicto(susc, ahora);
    const fin = susc && susc.fecha_fin && susc.fecha_fin.toDate ? susc.fecha_fin.toDate().toISOString().slice(0, 10) : "";
    filas.push({
      id: e.id,
      nombre: (e.data().nombre || "").replace(/[",\n]/g, " "),
      estado: susc ? susc.estado || "" : "(sin suscripción)",
      pagado_hasta: fin,
      precio_acordado: susc && susc.precio_acordado != null ? susc.precio_acordado : "",
      resultado: res,
      motivo,
    });
  }
  filas.sort((a, b) => (a.resultado === b.resultado ? a.nombre.localeCompare(b.nombre) : a.resultado === "BLOQUEADA" ? -1 : 1));
  if (csv) {
    console.log("id,nombre,estado,pagado_hasta,precio_acordado,resultado,motivo");
    filas.forEach((f) => console.log(Object.values(f).map((v) => `"${v}"`).join(",")));
  } else {
    console.table(filas);
  }
  const bloqueadas = filas.filter((f) => f.resultado === "BLOQUEADA").length;
  console.error(`\n${filas.length} empresas · ${bloqueadas} se bloquearían · ${filas.length - bloqueadas} pasan`);
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
