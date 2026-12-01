/**
 * FLUIX CRM — Script de reservas genérico para cualquier empresa
 * =============================================================
 * USO en Hostinger/WordPress — copia este bloque en el footer o en la página:
 *
 *   <form id="form-reserva"> ... </form>
 *   <div id="mensaje-resultado"></div>
 *
 *   <script>
 *     window.FluixReservaConfig = {
 *       empresaId: 'TU_EMPRESA_ID',   // ← ID del doc empresa en Firestore
 *       nombre:    'Mi Restaurante',   // ← Nombre para logs (opcional)
 *     };
 *   </script>
 *   <script src="https://planeaapp-4bea4.web.app/reservas_widget.js" defer></script>
 *
 * CAMPOS SOPORTADOS EN EL FORMULARIO (el script busca estos ids automáticamente):
 *   Obligatorios:
 *     - nombre / nombre_cliente
 *     - telefono / telefono_cliente / phone
 *     - fecha / date
 *     - hora / franja / franja_horaria / time_slot   → puede ser 'HH:MM' o 'HH:MM - HH:MM'
 *   Opcionales:
 *     - email / correo / email_cliente               → para emails de confirmación/cancelación
 *     - personas / numero_personas / comensales / num_personas
 *     - zona / mesa / preferencia_mesa               → 'terraza' | 'salon'
 *     - alergenos / alergias                         → checkbox → true/false
 *     - detalle_alergenos / alergias_detalle / cuales / detalle_alergias
 *     - notas / comentarios / observaciones / comments
 *     - servicio / servicio_sel
 *
 * ELEMENTOS DE FEEDBACK:
 *   - btn-submit         → botón de envío
 *   - mensaje-resultado  → div donde aparece el mensaje de éxito/error
 */

(function () {
  'use strict';

  var cfg = (window.FluixReservaConfig || {});
  var EMPRESA_ID = cfg.empresaId || '';
  // Puerta única de entrada de reservas (valida, anti-spam, aforo y avisos)
  var FN_RESERVA = cfg.endpoint ||
    'https://europe-west1-planeaapp-4bea4.cloudfunctions.net/crearReservaWeb';

  if (!EMPRESA_ID) {
    console.error('[FluixReservas] Falta window.FluixReservaConfig.empresaId');
    return;
  }

  // ── Poner fecha mínima = hoy ─────────────────────────────────
  var hoy = new Date().toISOString().split('T')[0];
  var fechaEl = document.getElementById('fecha') || document.getElementById('date');
  if (fechaEl) {
    fechaEl.min = hoy;
    if (!fechaEl.value) fechaEl.value = hoy;
  }

  // ── Horas libres reales (horario, cierres, antelación y aforo) ──────────
  // Si el campo de hora es un <select>, se rellena con los huecos libres del
  // día elegido. Si es un campo de texto, el servidor valida al enviar.
  var FN_HUECOS = cfg.endpointHuecos ||
    'https://europe-west1-planeaapp-4bea4.cloudfunctions.net/huecosReservaWeb';
  var horaEl = document.getElementById('hora') || document.getElementById('franja') ||
    document.getElementById('franja_horaria') || document.getElementById('time_slot');
  function cargarHuecos() {
    if (!fechaEl || !fechaEl.value || !horaEl || horaEl.tagName !== 'SELECT') return;
    var url = FN_HUECOS + '?empresa=' + encodeURIComponent(EMPRESA_ID) +
      '&fecha=' + encodeURIComponent(fechaEl.value);
    var servEl = document.getElementById('servicio_id');
    if (servEl && servEl.value) url += '&servicio=' + encodeURIComponent(servEl.value);
    horaEl.disabled = true;
    fetch(url).then(function (r) { return r.json(); }).then(function (d) {
      while (horaEl.firstChild) horaEl.removeChild(horaEl.firstChild);
      var huecos = (d && d.huecos) || [];
      var primera = document.createElement('option');
      primera.value = '';
      primera.textContent = huecos.length ? 'Elige una hora'
        : ((d && d.motivo) || 'No quedan horas libres este día');
      horaEl.appendChild(primera);
      huecos.forEach(function (h) {
        var o = document.createElement('option');
        o.value = h.hora;
        o.textContent = h.hora;
        horaEl.appendChild(o);
      });
      horaEl.disabled = !huecos.length;
    }).catch(function () { horaEl.disabled = false; });
  }
  if (fechaEl) fechaEl.addEventListener('change', cargarHuecos);
  cargarHuecos();

  // ── Lee un campo buscando por varios IDs posibles ────────────
  function valFlexible(ids) {
    for (var i = 0; i < ids.length; i++) {
      var el = document.getElementById(ids[i]);
      if (!el) continue;
      if (el.type === 'checkbox') return el.checked ? (el.value || 'si') : '';
      if (el.tagName === 'SELECT') return (el.value || '').trim();
      if (el.value !== undefined) return (el.value || '').trim();
    }
    return '';
  }

  function checkFlexible(ids) {
    for (var i = 0; i < ids.length; i++) {
      var el = document.getElementById(ids[i]);
      if (!el) continue;
      if (el.type === 'checkbox') return el.checked;
      var v = (el.value || '').toLowerCase();
      return v === 'si' || v === 'yes' || v === 'true' || v === '1';
    }
    return false;
  }

  function numFlexible(ids, def) {
    var v = parseInt(valFlexible(ids));
    return isNaN(v) ? def : v;
  }



  // ── Mostrar mensaje ──────────────────────────────────────────
  function mostrarMensaje(texto, exito) {
    var div = document.getElementById('mensaje-resultado');
    if (!div) return;
    div.textContent   = texto;
    div.className     = exito ? 'exito' : 'error';
    div.style.display = 'block';
    div.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
  }

  function formatFecha(str) {
    var p = str.split('-');
    return p[2] + '/' + p[1] + '/' + p[0];
  }

  // ── Listener del formulario ──────────────────────────────────
  var form = document.getElementById('form-reserva');
  if (!form) {
    console.warn('[FluixReservas] No se encontró #form-reserva');
    return;
  }

  form.addEventListener('submit', function (e) {
    e.preventDefault();

    // ── Leer campos con fallback múltiple de IDs ─────────────
    var fecha    = valFlexible(['fecha', 'date', 'fecha_reserva']);
    var hora     = valFlexible(['hora', 'franja', 'franja_horaria', 'time_slot', 'horario']);
    var nombre   = valFlexible(['nombre', 'nombre_cliente', 'name']);
    var telefono = valFlexible(['telefono', 'telefono_cliente', 'phone', 'tel']);
    var email    = valFlexible(['email', 'correo', 'email_cliente', 'mail']);

    var numPersonas = numFlexible(
      ['personas', 'numero_personas', 'num_personas', 'comensales', 'guests'], 1
    );
    var servicio = valFlexible(['servicio', 'servicio_sel', 'service']);
    var zona     = valFlexible(['zona', 'mesa', 'preferencia_mesa', 'table', 'table_preference']);
    var alergenos       = checkFlexible(['alergenos', 'alergias', 'alergias_intolerancia', 'has_alergias']);
    var detalleAlergenos = alergenos
      ? valFlexible(['detalle_alergenos', 'alergias_detalle', 'cuales', 'detalle_alergias', 'allergens_detail'])
      : '';
    var notas = valFlexible(['notas', 'comentarios', 'comments', 'observaciones', 'nota']);

    // ── Validación ────────────────────────────────────────────
    if (!fecha || !nombre || !telefono) {
      mostrarMensaje('Por favor rellena los campos obligatorios: nombre, teléfono y fecha.', false);
      return;
    }
    if (!hora) {
      mostrarMensaje('Por favor selecciona una franja horaria.', false);
      return;
    }

    var btn = document.getElementById('btn-submit');
    if (btn) { btn.disabled = true; btn.textContent = 'Enviando...'; }

    // ── Parsear hora (puede ser 'HH:MM' o 'HH:MM - HH:MM') ──
    var horaParsed = hora.split(' - ')[0].split(' – ')[0].trim();
    var matchHora = horaParsed.match(/(\d{1,2}):(\d{2})/);
    var horaH = matchHora ? parseInt(matchHora[1]) : 20;
    var horaM = matchHora ? parseInt(matchHora[2]) : 0;

    // Limpiar hora para mostrar en el mensaje
    var horaDisplay = (matchHora ? horaParsed : hora).substring(0, 5);

    // ── Parsear fecha (evitar UTC shift en España UTC+2) ─────
    var ymd = fecha.split('-');
    var fechaObj = new Date(
      parseInt(ymd[0]), parseInt(ymd[1]) - 1, parseInt(ymd[2]),
      horaH, horaM, 0
    );

    // ── Enviar por la puerta única (Cloud Function crearReservaWeb) ─────────
    // Valida, aplica el límite anti-spam y el aforo, decide si queda
    // confirmada o pendiente (según el negocio) y avisa a negocio y cliente.
    var tieneAlergenos = alergenos && String(alergenos).toLowerCase() !== 'no';
    var honeypot = form.querySelector('[name="website"]');
    var entrada = {
      empresaId: EMPRESA_ID,
      nombre:    nombre,
      telefono:  telefono,
      email:     email || null,
      fechaHora: fechaObj.toISOString(),
      personas:  numPersonas ? parseInt(numPersonas, 10) : null,
      servicio:  servicio || null,
      zona:      zona || null,
      alergenos: tieneAlergenos ? (detalleAlergenos || 'Sí') : null,
      notas:     notas || null,
      website:   honeypot ? honeypot.value : ''
    };

    fetch(FN_RESERVA, {
      method:  'POST',
      headers: { 'Content-Type': 'application/json' },
      body:    JSON.stringify(entrada)
    })
    .then(function (res) {
      return res.json().catch(function () { return {}; }).then(function (r) {
        if (!res.ok || !r.ok) throw new Error(r.error || ('HTTP ' + res.status));
        return r;
      });
    })
    .then(function (r) {
      var cuando = 'para el ' + formatFecha(fecha) + ' a las ' + horaDisplay;
      mostrarMensaje(r.estado === 'confirmada'
        ? '✅ ¡Reserva confirmada ' + cuando + '! ' + (email ? 'Te hemos enviado un email.' : '')
        : '✅ ¡Solicitud recibida ' + cuando + '! Te confirmaremos en breve.', true);
      form.reset();
      if (fechaEl) fechaEl.value = hoy;
    })
    .catch(function (err) {
      console.error('[FluixReservas] Error guardando reserva:', err);
      // Mensajes claros del servidor (aforo completo, fecha pasada…)
      var msg = err && err.message && err.message.indexOf('HTTP') !== 0 ? err.message : '';
      mostrarMensaje((msg ? msg + '. ' : 'Error al enviar la reserva. ') +
        'Inténtalo de nuevo o llámanos directamente.', false);
    })
    .finally(function () {
      if (btn) { btn.disabled = false; btn.textContent = 'Solicitar Reserva'; }
    });
  });

})();
