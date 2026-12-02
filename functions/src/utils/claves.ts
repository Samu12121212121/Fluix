import { timingSafeEqual, createHash } from "crypto";

/**
 * Compara una clave recibida con la esperada en tiempo constante.
 * Falla si la esperada está vacía (secreto sin configurar).
 */
export function claveValida(recibida: string | undefined | null, esperada: string | undefined | null): boolean {
  if (!recibida || !esperada) return false;
  const a = createHash("sha256").update(recibida).digest();
  const b = createHash("sha256").update(esperada).digest();
  return timingSafeEqual(a, b);
}
