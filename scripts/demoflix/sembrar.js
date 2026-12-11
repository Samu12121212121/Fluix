// Rellena DemoFlix con datos de ejemplo para grabar vídeos (bar + peluquería).
// Idempotente: todos los documentos llevan id fijo con prefijo «dv_» y
// `demo_video: true`, así que volver a ejecutarlo sobrescribe en vez de duplicar.
const crypto = require('crypto');
const { iniciar } = require('./conexion');
const D = require('./datos');

const admin = iniciar();
const db = admin.firestore();
const TS = admin.firestore.Timestamp;
const FV = admin.firestore.FieldValue;

const HOY = new Date();
const pad = (n) => String(n).padStart(2, '0');
const ymd = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const dia = (offset, h = 0, m = 0) => { const d = new Date(HOY); d.setDate(d.getDate() + offset); d.setHours(h, m, 0, 0); return d; };
const r2 = (x) => Math.round(x * 100) / 100;
let semilla = 7;
const azar = () => { semilla = (semilla * 16807) % 2147483647; return (semilla - 1) / 2147483646; };
const elige = (arr) => arr[Math.floor(azar() * arr.length)];
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');

class Lote {
  constructor() { this.b = db.batch(); this.n = 0; this.total = 0; }
  async set(ref, data, merge = false) {
    this.b.set(ref, data, merge ? { merge: true } : {}); this.n++; this.total++;
    if (this.n >= 400) await this.flush();
  }
  async flush() { if (this.n) { await this.b.commit(); this.b = db.batch(); this.n = 0; } }
}

async function imagenValida(url) {
  try {
    const r = await fetch(url, { method: 'GET', redirect: 'follow' });
    const ok = r.ok && (r.headers.get('content-type') || '').startsWith('image/');
    await r.arrayBuffer();
    return ok;
  } catch { return false; }
}

async function buscarEmpresa() {
  const e = await db.collection('empresas').doc('demo_empresa_fluix2026').get();
  if (!e.exists) throw new Error('No existe la empresa demo_empresa_fluix2026');
  return e;
}

async function main() {
  const empresa = await buscarEmpresa();
  const EID = empresa.id;
  const eref = empresa.ref;
  console.log(`Empresa: ${EID} (${empresa.data().nombre})`);
  const L = new Lote();
  const base = { demo_video: true };

  // ── 1. Empleados: 2 nuevos + turnos para todos ──────────────────────────
  const u1 = (await db.collection('usuarios').where('empresa_id', '==', EID).get()).docs;
  const u2 = (await db.collection('usuarios').where('empresa_ids', 'array-contains', EID).get()).docs;
  const usuarios = [...u1, ...u2.filter((d) => !u1.some((x) => x.id === d.id))].filter((d) => !d.id.startsWith('dv_'));
  console.log(`  Usuarios actuales: ${usuarios.map((u) => `${u.data().nombre || u.id} (${u.data().rol})`).join(', ')}`);
  const plantilla = usuarios.find((u) => (u.data().rol || '') !== 'admin' && (u.data().rol || '') !== 'propietario') || usuarios[0];
  const tpl = plantilla ? plantilla.data() : {};
  for (const e of D.EMPLEADOS_NUEVOS) {
    const t = D.TURNOS[e.turno];
    await L.set(db.collection('usuarios').doc(e.id), {
      ...base,
      nombre: e.nombre,
      correo: `${e.id.replace('dv_emp_', '')}@demoflix.example.com`,
      email: `${e.id.replace('dv_emp_', '')}@demoflix.example.com`,
      telefono: e.id.endsWith('carmen') ? '+34 600 111 222' : '+34 600 333 444',
      rol: tpl.rol && tpl.rol !== 'admin' && tpl.rol !== 'propietario' ? tpl.rol : 'staff',
      empresa_id: EID,
      activo: true,
      estado: 'activo',
      permisos: tpl.permisos || [],
      puesto: e.puesto,
      departamento: 'Sala',
      color_index: e.color_index,
      hora_entrada: t.hora_entrada,
      hora_salida: t.hora_salida,
      turno: e.turno,
      fecha_creacion: dia(-60).toISOString(),
      fecha_alta: TS.fromDate(dia(-60)),
      ...(tpl.datos_nomina ? { datos_nomina: { ...tpl.datos_nomina, nif: e.id.endsWith('carmen') ? '12345678Z' : '87654321X', nss: '190000000001', salario_bruto_anual: 18200, tipo_contrato: 'indefinido' } } : {}),
    }, true);
  }
  // Empleados existentes: turno asignado (sin tocar el resto de sus datos)
  const todos = [];
  for (const [i, u] of usuarios.entries()) {
    const d = u.data();
    if (d.activo === false) continue;
    const turno = i % 2 === 0 ? 'partido' : 'tarde';
    todos.push({ id: u.id, nombre: d.nombre || 'Empleado', turno });
    if (!d.hora_entrada) await L.set(u.ref, { hora_entrada: D.TURNOS[turno].hora_entrada, hora_salida: D.TURNOS[turno].hora_salida, turno }, true);
  }
  D.EMPLEADOS_NUEVOS.forEach((e) => todos.push({ id: e.id, nombre: e.nombre, turno: e.turno, pin: e.pin }));

  // PIN de fichaje (solo si no tienen ya uno)
  const efSnap = await eref.collection('empleados_fichaje').get();
  const pins = new Set(efSnap.docs.map((d) => d.data().pin));
  const conPin = new Set(efSnap.docs.map((d) => d.id));
  let pinLibre = 4321;
  for (const e of todos) {
    if (conPin.has(e.id)) continue;
    let pin = e.pin;
    while (!pin || pins.has(pin)) pin = String(pinLibre++);
    pins.add(pin);
    await L.set(eref.collection('empleados_fichaje').doc(e.id), { ...base, nombre: e.nombre, pin, empresa_id: EID, activo: true, creado_at: FV.serverTimestamp() });
    console.log(`  PIN ${e.nombre}: ${pin}`);
  }

  // ── 2. Fichajes: 4 semanas (lunes a sábado, cada uno libra un día) + hoy ──
  const yaFichado = new Set((await eref.collection('fichajes').get()).docs
    .filter((d) => !d.data().demo_video).map((d) => `${d.data().empleado_id}|${d.data().fecha}`));
  let nFich = 0;
  for (let off = -28; off <= 0; off++) {
    const f = dia(off);
    if (f.getDay() === 0) continue; // domingo cerrado
    for (const [i, e] of todos.entries()) {
      if (off < 0 && f.getDay() === ((i % 6) + 1) && azar() < 0.9) continue; // día libre
      const fecha = ymd(f);
      if (yaFichado.has(`${e.id}|${fecha}`)) continue;
      const t = D.TURNOS[e.turno];
      const desv = () => Math.round(azar() * 14) - 6;
      const entrada = dia(off, t.entrada[0], t.entrada[1] + desv());
      if (off === 0 && entrada > HOY) continue; // aún no ha entrado
      const enCurso = off === 0;
      const salida = enCurso ? null : dia(off, t.salida[0], t.salida[1] + desv() + (azar() < 0.12 ? 60 : 0));
      const pIni = dia(off, t.pausa[0], t.pausa[1] + desv());
      const pausaHecha = !enCurso || pIni < HOY;
      const pausas = pausaHecha ? [{ inicio: TS.fromDate(pIni), fin: TS.fromDate(new Date(pIni.getTime() + t.pausa[2] * 60000)) }] : [];
      const disp = 'tablet_barra';
      const doc = {
        ...base,
        empleado_id: e.id, empleado_nombre: e.nombre, fecha,
        entrada: TS.fromDate(entrada), salida: salida ? TS.fromDate(salida) : null, pausas,
        tipo_horas: salida && salida - entrada > 9 * 3600000 ? 'extraordinarias' : 'ordinarias',
        dispositivo_id: disp, creado_at: TS.fromDate(entrada),
        firma_integridad: sha(`${e.id}|${fecha}|${entrada.getTime()}|${disp}`),
        fotos_entrada: [],
        es_correccion: false, correccion_de: null, motivo_correccion: null, corregido_por_uid: null, corregido_at: null,
      };
      if (salida) doc.firma_salida = sha(`${e.id}|${fecha}|${entrada.getTime()}|${salida.getTime()}|${disp}`);
      await L.set(eref.collection('fichajes').doc(`dv_${e.id}_${fecha}`), doc);
      nFich++;
    }
  }
  console.log(`  Fichajes: ${nFich}`);

  // ── 3. Clientes ─────────────────────────────────────────────────────────
  const clientes = [];
  D.NOMBRES.forEach((n, i) => {
    const [nom, ape] = n.split(' ');
    clientes.push({ id: `dv_cli_${pad(i + 1)}`, nombre: n, telefono: `+34 6${pad(10 + i)} ${100 + i * 7} ${200 + i * 3}`,
      correo: `${nom.toLowerCase().normalize('NFD').replace(/[^a-z]/g, '')}.${ape.toLowerCase().normalize('NFD').replace(/[^a-z]/g, '')}@example.com`,
      nif: '', direccion: '', localidad: 'Guadalajara', codigo_postal: '19001', etiquetas: [elige(['habitual', 'nuevo', 'vip', 'habitual'])] });
  });
  D.EMPRESAS_CLIENTES.forEach((c, i) => clientes.push({ id: `dv_cli_emp_${i + 1}`, nombre: c.nombre, telefono: `949 ${300 + i * 11} ${400 + i}`,
    correo: `administracion@cliente${i + 1}.example.com`, nif: c.nif, direccion: c.direccion, localidad: c.localidad, codigo_postal: c.cp, etiquetas: ['empresa'] }));
  for (const [i, c] of clientes.entries()) {
    const registro = dia(-200 + i * 6);
    await L.set(eref.collection('clientes').doc(c.id), {
      ...base, nombre: c.nombre, nombre_lower: c.nombre.toLowerCase(), telefono: c.telefono, correo: c.correo, nif: c.nif,
      direccion: c.direccion, localidad: c.localidad, codigo_postal: c.codigo_postal,
      total_gastado: r2(20 + azar() * 480), ultima_visita: TS.fromDate(dia(-Math.floor(azar() * 30))),
      numero_reservas: Math.floor(azar() * 12), etiquetas: c.etiquetas, notas: '', fecha_registro: TS.fromDate(registro),
      activo: true, es_intracomunitario: false, estado_cliente: 'activo', ficha_incompleta: false, no_contactar: false,
      origen: 'automatico', ultima_actividad: TS.fromDate(dia(-Math.floor(azar() * 20))),
    });
  }
  console.log(`  Clientes: ${clientes.length}`);

  // ── 4. Proveedores + facturas recibidas ─────────────────────────────────
  for (const p of D.PROVEEDORES) {
    await L.set(eref.collection('proveedores').doc(`dv_prov_${p.id}`), { ...base, nombre: p.nombre, nif: p.nif, email: p.email,
      telefono: p.telefono, categoria: p.categoria, direccion: p.direccion, ciudad: p.ciudad, activo: true, fecha_alta: TS.fromDate(dia(-300)) });
  }
  const gastos = [['makro', 10, 380], ['cerveza', 21, 420], ['cafe', 10, 160], ['fruta', 4, 120], ['luz', 21, 310], ['local', 21, 1200], ['cosmetica', 21, 240]];
  let nRec = 0;
  for (let mes = 0; mes < 3; mes++) {
    for (const [pid, iva, baseMedia] of gastos) {
      const p = D.PROVEEDORES.find((x) => x.id === pid);
      const emision = dia(-mes * 30 - Math.floor(azar() * 20) - 2, 10);
      const bi = r2(baseMedia * (0.8 + azar() * 0.4));
      const cuota = r2(bi * iva / 100);
      const ret = pid === 'local' ? r2(bi * 0.19) : 0;
      const pagada = mes > 0 || azar() < 0.5;
      await L.set(eref.collection('facturas_recibidas').doc(`dv_rec_${pid}_${mes}`), {
        ...base, empresa_id: EID, numero_factura: `${pid.slice(0, 3).toUpperCase()}-${emision.getFullYear()}-${pad(emision.getMonth() + 1)}${100 + mes}`,
        serie: null, fecha_emision: TS.fromDate(emision), fecha_recepcion: TS.fromDate(dia(-mes * 30 - 1, 12)),
        nif_proveedor: p.nif, es_intracomunitario: false, nombre_proveedor: p.nombre, direccion_proveedor: `${p.direccion}, ${p.ciudad}`,
        telefono_proveedor: p.telefono, proveedor_id: `dv_prov_${pid}`, base_imponible: bi, porcentaje_iva: iva, importe_iva: cuota,
        importe_no_sujeto: 0, iva_deducible: true, descuento_global: 0, recargo_equivalencia: 0,
        total_con_impuestos: r2(bi + cuota - ret), porcentaje_retencion: pid === 'local' ? 19 : 0, importe_retencion: ret,
        estado: pagada ? 'pagada' : 'pendiente', fecha_pago: pagada ? TS.fromDate(new Date(emision.getTime() + 5 * 86400000)) : null,
        metodo_pago: pid === 'local' || pid === 'luz' ? 'domiciliacion' : 'transferencia', es_arrendamiento: pid === 'local',
        ...(pid === 'local' ? { nif_arrendador: p.nif, concepto_arrendamiento: 'Alquiler del local' } : {}),
        notas: '', currency: 'EUR', fecha_creacion: TS.fromDate(emision), fecha_actualizacion: TS.fromDate(emision),
      });
      nRec++;
    }
  }
  console.log(`  Proveedores: ${D.PROVEEDORES.length} · facturas recibidas: ${nRec}`);

  // ── 5. Facturas emitidas (eventos, catering, bonos) ─────────────────────
  const cfgRef = eref.collection('configuracion').doc('facturacion');
  const cfg = (await cfgRef.get()).data() || {};
  const anio = HOY.getFullYear();
  let num = cfg.anio_ultimo_fac === anio ? (cfg.ultimo_numero_fac || 0) : 0;
  const conceptos = [['Menú de grupo (por persona)', 10, 25], ['Catering de empresa', 10, 18], ['Alquiler de reservado', 21, 150],
    ['Bono 5 cortes de pelo', 21, 60], ['Desayunos de trabajo', 10, 6.5], ['Coctel de bienvenida (por persona)', 10, 12]];
  const yaFacturas = (await eref.collection('facturas').where('demo_video', '==', true).get()).docs.map((d) => d.id);
  if (yaFacturas.length) console.log(`  Facturas de ejemplo ya creadas (${yaFacturas.length}), no se repiten`);
  else {
    for (let i = 0; i < 14; i++) {
      const cli = i % 3 === 0 ? clientes[Math.floor(azar() * D.NOMBRES.length)] : clientes[D.NOMBRES.length + (i % D.EMPRESAS_CLIENTES.length)];
      const emision = dia(-80 + i * 6, 12);
      const lineas = [];
      const nl = 1 + Math.floor(azar() * 2);
      for (let k = 0; k < nl; k++) {
        const [desc, iva, precio] = conceptos[(i + k * 2) % conceptos.length];
        lineas.push({ descripcion: desc, precio_unitario: precio, cantidad: precio > 100 ? 1 : 8 + Math.floor(azar() * 30), porcentaje_iva: iva, descuento: 0, recargo_equivalencia: 0, referencia: null });
      }
      const subtotal = r2(lineas.reduce((s, l) => s + l.precio_unitario * l.cantidad, 0));
      const totalIva = r2(lineas.reduce((s, l) => s + l.precio_unitario * l.cantidad * l.porcentaje_iva / 100, 0));
      const vence = new Date(emision.getTime() + 30 * 86400000);
      const estado = vence < HOY ? (i % 5 === 2 ? 'vencida' : 'pagada') : 'pendiente';
      num++;
      const numero = `F-${anio}-${String(num).padStart(4, '0')}`;
      const metodo = elige(['transferencia', 'tarjeta', 'bizum']);
      await L.set(eref.collection('facturas').doc(`dv_fac_${pad(i + 1)}`), {
        ...base, empresa_id: EID, numero_factura: numero, serie: 'fac', tipo: 'venta_directa', estado,
        cliente_nombre: cli.nombre, cliente_telefono: cli.telefono, cliente_correo: cli.correo,
        datos_fiscales: cli.nif ? { nif: cli.nif, razon_social: cli.nombre, direccion: cli.direccion, codigo_postal: cli.codigo_postal, ciudad: cli.localidad, pais: 'España', es_intracomunitario: false } : null,
        lineas, subtotal, total_iva: totalIva, total: r2(subtotal + totalIva), descuento_global: 0, importe_descuento_global: 0,
        porcentaje_irpf: 0, retencion_irpf: 0, total_recargo_equivalencia: 0, dias_vencimiento: 30, metodo_pago: metodo,
        notas_internas: null, notas_cliente: null, fecha_operacion: TS.fromDate(emision),
        historial: [{ usuario_id: '', usuario_nombre: 'Sistema', accion: 'creada', descripcion: 'Factura creada', fecha: TS.fromDate(emision) }],
        fecha_emision: TS.fromDate(emision), fecha_vencimiento: TS.fromDate(vence),
        fecha_pago: estado === 'pagada' ? TS.fromDate(new Date(emision.getTime() + 7 * 86400000)) : null,
      });
    }
    await L.set(cfgRef, { ultimo_numero_fac: num, anio_ultimo_fac: anio }, true);
    console.log(`  Facturas emitidas: 14 (hasta ${num})`);
  }

  // ── 6. Catálogo de comida con fotos + categorías del TPV ────────────────
  // Los productos que ya había (no de comida) se desactivan; se guarda cuáles para poder reactivarlos.
  const previos = (await eref.collection('catalogo').get()).docs.filter((d) => !d.id.startsWith('dv_') && d.data().activo !== false);
  if (previos.length) {
    await eref.collection('configuracion').doc('demo_video').set({ catalogo_desactivado: FV.arrayUnion(...previos.map((d) => d.id)) }, { merge: true });
    for (const d of previos) await L.set(d.ref, { activo: false }, true);
    console.log(`  Catálogo anterior desactivado: ${previos.map((d) => d.data().nombre).join(', ')}`);
  }
  const fallback = {};
  for (const [i, p] of D.CATALOGO.entries()) {
    let img = null;
    for (const u of p.fotos) { if (await imagenValida(u)) { img = u; break; } }
    if (!img) { img = fallback[p.categoria] || null; console.log(`  ⚠ sin foto válida: ${p.nombre}`); }
    fallback[p.categoria] = fallback[p.categoria] || img;
    await L.set(eref.collection('catalogo').doc(`dv_prod_${pad(i + 1)}`), {
      ...base, empresa_id: EID, nombre: p.nombre, descripcion: p.descripcion, categoria: p.categoria, precio: p.precio,
      imagen_url: img, thumbnail_url: img, activo: true, destacado: i % 7 === 0, tiene_variantes: false, variantes: [], etiquetas: [],
      alergenos: p.alergenos, destino: p.destino, iva_porcentaje: 10, precio_coste: r2(p.precio * 0.32), control_stock: false,
      sku: `DF-${pad(i + 1)}`, fecha_creacion: TS.fromDate(dia(-40)), fecha_actualizacion: TS.fromDate(HOY),
    });
  }
  for (const [i, c] of D.CATEGORIAS_TPV.entries()) {
    await L.set(eref.collection('categorias_tpv').doc(`dv_cat_${pad(i + 1)}`), { ...base, nombre: c, orden: i, creado: TS.fromDate(dia(-40)) });
  }
  console.log(`  Catálogo: ${D.CATALOGO.length} productos`);

  // Mesas (solo si la empresa no tiene)
  {
    const plano = [['Salón', 4, 'rect'], ['Salón', 4, 'rect'], ['Salón', 6, 'rect'], ['Salón', 2, 'circle'], ['Salón', 4, 'circle'],
      ['Salón', 8, 'rect'], ['Terraza', 4, 'circle'], ['Terraza', 4, 'circle'], ['Terraza', 2, 'circle'], ['Terraza', 6, 'rect']];
    for (const [i, [zona, cap, forma]] of plano.entries()) {
      const col = i % 4; const fila = Math.floor((zona === 'Salón' ? i : i - 6) / 4);
      await L.set(eref.collection('mesas').doc(`dv_mesa_${pad(i + 1)}`), { ...base, numero: i + 1, nombre: `Mesa ${i + 1}`, zona, capacidad: cap,
        estado: 'libre', forma, mesa_ancho: forma === 'circle' ? 0.15 : 0.18, mesa_alto: forma === 'circle' ? 0.15 : 0.14, pos_x: 0.08 + col * 0.22, pos_y: 0.1 + fila * 0.3, comanda_id: null, camarero_uid: null, fecha_apertura: null,
        fecha_creacion: TS.fromDate(dia(-40)) });
    }
    await L.set(eref.collection('mesas').doc('dv_mesa_barra'), { ...base, numero: 11, nombre: 'Barra', zona: 'Salón', capacidad: 6, estado: 'libre', forma: 'bar', mesa_ancho: 0.32, mesa_alto: 0.1,
      pos_x: 0.1, pos_y: 0.75, comanda_id: null, camarero_uid: null, fecha_apertura: null, fecha_creacion: TS.fromDate(dia(-40)) });
    console.log('  Mesas: 11 (las 3 que ya había no se tocan)');
  }

  // ── 7. Peluquería: servicios + citas (pasado reciente, hoy y próximos días) ──
  const servicios = D.SERVICIOS_PELU.map(([nombre, categoria, precio, min, desc], i) => ({ id: `dv_serv_${pad(i + 1)}`, nombre, categoria, precio, duracion_minutos: min, descripcion: desc }));
  for (const s of servicios) {
    await L.set(eref.collection('servicios').doc(s.id), { ...base, nombre: s.nombre, descripcion: s.descripcion, precio: s.precio,
      duracion_minutos: s.duracion_minutos, duracion: s.duracion_minutos, categoria: s.categoria, activo: true, imagenes: [], configuracion_adicional: {},
      fecha_creacion: TS.fromDate(dia(-40)), fecha_modificacion: TS.fromDate(HOY) });
  }
  const profes = todos.slice(0, 4);
  let nCitas = 0;
  for (let off = -3; off <= 4; off++) {
    const f = dia(off);
    if (f.getDay() === 0) continue;
    for (const [pi, pr] of profes.entries()) {
      let min = 9 * 60 + pi * 15;
      const n = off === 0 ? 5 : 3 + Math.floor(azar() * 2);
      for (let k = 0; k < n; k++) {
        const s = servicios[(pi * 3 + k + off + 12) % servicios.length];
        const cli = clientes[(pi * 7 + k * 3 + off + 30) % D.NOMBRES.length];
        const ini = dia(off, Math.floor(min / 60), min % 60);
        const fin = new Date(ini.getTime() + s.duracion_minutos * 60000);
        const estado = fin < HOY ? (azar() < 0.08 ? 'no_asistio' : 'completada') : 'confirmada';
        const hora = `${pad(ini.getHours())}:${pad(ini.getMinutes())}`;
        await L.set(eref.collection('reservas').doc(`dv_cita_${ymd(f)}_${pi}_${k}`), {
          ...base, cliente_nombre: cli.nombre, nombre_cliente: cli.nombre, cliente_id: cli.id, cliente_telefono: null, cliente_email: null,
          fecha: ymd(f), hora_inicio: hora, fecha_hora: TS.fromDate(ini), duracion_minutos: s.duracion_minutos, estado,
          canal: 'manual', origen: 'tpv_peluqueria', entrada_via: 'demo_video', precio: s.precio, notas: null, fecha_creacion: TS.fromDate(dia(off - 2, 10)),
          prof_id: pr.id, profesional_id: pr.id, profesional_nombre: pr.nombre,
          servicios: [{ id: s.id, nombre: s.nombre, precio: s.precio, duracion_minutos: s.duracion_minutos }], servicio_nombre: s.nombre,
          recordatorio_enviado: true, recordatorio_cliente_enviado: true, valoracion_solicitada: true, es_walkin: false,
        });
        nCitas++;
        min += s.duracion_minutos + (azar() < 0.5 ? 15 : 30);
      }
    }
  }
  console.log(`  Servicios: ${servicios.length} · citas: ${nCitas}`);

  await L.flush();
  await eref.collection('configuracion').doc('demo_video').set({ ultima_carga: FV.serverTimestamp(), documentos: L.total }, { merge: true });
  console.log(`\n✅ Hecho: ${L.total} escrituras en ${EID}`);
}

main().catch((e) => { console.error(e); process.exit(1); });
