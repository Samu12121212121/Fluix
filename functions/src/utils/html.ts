/**
 * utils/html.ts — Escapado de texto para insertarlo en HTML (emails y
 * páginas de las Cloud Functions). Todo dato que venga de un formulario
 * (nombre, notas, campos extra…) debe pasar por aquí.
 */

const MAPA: Record<string, string> = {
  "&": "&amp;",
  "<": "&lt;",
  ">": "&gt;",
  '"': "&quot;",
  "'": "&#39;",
};

export function escapeHtml(valor: unknown): string {
  if (valor === null || valor === undefined) return "";
  return String(valor).replace(/[&<>"']/g, (c) => MAPA[c]);
}
