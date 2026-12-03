import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/paleta_reservas.dart';
import 'ajustes_modelo.dart';
import 'ajustes_ui.dart';

/// Reglas: duración, plazas, antelación y confirmación.
class SeccionReglas extends StatelessWidget {
  final AjustesReservas a;
  final VoidCallback onCambio;
  const SeccionReglas({super.key, required this.a, required this.onCambio});

  @override
  Widget build(BuildContext context) {
    void set(VoidCallback f) {
      f();
      onCambio();
    }

    return Column(children: [
      TarjetaAjustes(
        titulo: 'Cómo se reparten las horas',
        hijos: [
          if (a.horasFijas.isNotEmpty)
            AvisoAjustes(
              icono: Icons.warning_amber_rounded,
              color: const Color(0xFFF59E0B),
              texto: 'Tienes horas fijas elegidas a mano para ${a.horasFijas.length} '
                  'día${a.horasFijas.length == 1 ? '' : 's'}; esos días no se usan las franjas.',
              accion: TextButton(
                onPressed: () => set(() => a.horasFijas = {}),
                child: const Text('Usar franjas'),
              ),
            ),
          FilaAjuste(
            titulo: 'Cada cuánto se puede reservar',
            ayuda: 'Separación entre horas ofrecidas y duración por defecto de una reserva '
                '(si el servicio tiene su propia duración, se usa la del servicio).',
            apilar: true,
            control: OpcionesChips<int>(
              valor: a.slotMin,
              opciones: const [(15, '15 min'), (20, '20 min'), (30, '30 min'), (45, '45 min'),
                (60, '1 h'), (90, '1 h 30'), (120, '2 h')],
              onCambio: (v) => set(() => a.slotMin = v),
            ),
          ),
          FilaAjuste(
            titulo: 'Reservas a la vez',
            ayuda: 'Cuántas reservas pueden coincidir en el mismo momento (mesas, sillones…).',
            control: Contador(
              valor: a.aforo,
              max: 200,
              texto: (v) => v == 0 ? 'Sin límite' : '$v',
              onCambio: (v) => set(() => a.aforo = v),
            ),
          ),
        ],
      ),
      TarjetaAjustes(
        titulo: 'Antelación',
        descripcion: 'Evita reservas de última hora o con demasiado tiempo.',
        hijos: [
          FilaAjuste(
            titulo: 'Mínimo antes de la cita',
            apilar: true,
            control: OpcionesChips<int>(
              valor: a.antelacionMinHoras,
              opciones: const [(0, 'Sin mínimo'), (1, '1 h'), (2, '2 h'), (4, '4 h'),
                (12, '12 h'), (24, '1 día'), (48, '2 días')],
              onCambio: (v) => set(() => a.antelacionMinHoras = v),
            ),
          ),
          FilaAjuste(
            titulo: 'Como máximo con',
            apilar: true,
            control: OpcionesChips<int>(
              valor: a.antelacionMaxDias,
              opciones: const [(7, '1 semana'), (14, '2 semanas'), (30, '1 mes'), (60, '2 meses'),
                (90, '3 meses'), (180, '6 meses'), (0, 'Sin límite')],
              onCambio: (v) => set(() => a.antelacionMaxDias = v),
            ),
          ),
        ],
      ),
      TarjetaAjustes(
        titulo: 'Confirmación',
        descripcion: 'Qué pasa cuando un cliente reserva por la web, Explorar o WhatsApp.',
        hijos: [
          _OpcionGrande(
            seleccionada: !a.requiereConfirmacion,
            icono: Icons.flash_on_rounded,
            titulo: 'Automática',
            texto: 'La reserva queda confirmada al momento y el cliente recibe la confirmación.',
            onTap: () => set(() => a.requiereConfirmacion = false),
          ),
          const SizedBox(height: 10),
          _OpcionGrande(
            seleccionada: a.requiereConfirmacion,
            icono: Icons.how_to_reg_rounded,
            titulo: 'Manual',
            texto: 'Te llega como «por confirmar»; el cliente recibe el aviso cuando la aceptas.',
            onTap: () => set(() => a.requiereConfirmacion = true),
          ),
        ],
      ),
    ]);
  }
}

class _OpcionGrande extends StatelessWidget {
  final bool seleccionada;
  final IconData icono;
  final String titulo;
  final String texto;
  final VoidCallback onTap;
  const _OpcionGrande({required this.seleccionada, required this.icono, required this.titulo,
      required this.texto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    const c = PaletaReservas.primario;
    return Material(
      color: seleccionada ? c.withValues(alpha: 0.08) : p.franja,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: seleccionada ? c : p.borde, width: seleccionada ? 1.6 : 1),
          ),
          child: Row(children: [
            Icon(icono, color: seleccionada ? c : p.secundario),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14,
                    color: seleccionada ? c : p.texto)),
                const SizedBox(height: 2),
                Text(texto, style: TextStyle(fontSize: 12.5, color: p.secundario, height: 1.35)),
              ]),
            ),
            Icon(seleccionada ? Icons.radio_button_checked : Icons.radio_button_off,
                color: seleccionada ? c : p.tenue),
          ]),
        ),
      ),
    );
  }
}

/// Canales: web, enlace directo y Explorar.
class SeccionCanales extends StatelessWidget {
  final AjustesReservas a;
  final String empresaId;
  final VoidCallback onCambio;
  const SeccionCanales({super.key, required this.a, required this.empresaId, required this.onCambio});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final enlace = 'https://planeaapp-4bea4.web.app/reservar/$empresaId';
    final codigo = '<script>window.FluixReservaConfig = { empresaId: \'$empresaId\' };</script>\n'
        '<script src="https://planeaapp-4bea4.web.app/reservas_widget.js" defer></script>';

    Widget copiable(String titulo, String valor, {bool codigoBloque = false}) => Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(color: p.franja, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.borde)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.secundario)),
                const SizedBox(height: 4),
                SelectableText(valor, style: TextStyle(
                    fontSize: 12, color: p.texto, fontFamily: codigoBloque ? 'monospace' : null)),
              ]),
            ),
            IconButton(
              tooltip: 'Copiar',
              icon: Icon(Icons.copy_rounded, size: 18, color: p.secundario),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: valor));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiado')));
              },
            ),
          ]),
        );

    return Column(children: [
      TarjetaAjustes(
        titulo: 'Reservas desde tu web',
        descripcion: 'Tu web ofrece solo las horas libres según el horario y las reglas de aquí.',
        accion: Switch.adaptive(
          value: a.webActiva,
          activeTrackColor: PaletaReservas.primario,
          onChanged: (v) {
            a.webActiva = v;
            onCambio();
          },
        ),
        hijos: [
          if (!a.webActiva)
            const AvisoAjustes(icono: Icons.pause_circle_outline, color: Color(0xFFEF4444),
                texto: 'Las reservas web están pausadas: el formulario de tu web las rechazará.'),
          copiable('Enlace directo para reservar (compártelo en redes o WhatsApp)', enlace),
          copiable('Código para pegar en tu web', codigo, codigoBloque: true),
        ],
      ),
      const TarjetaAjustes(
        titulo: 'Explorar (app de clientes)',
        descripcion: 'Si tu negocio está publicado en Explorar, los clientes reservan con este '
            'mismo horario, cierres y reglas.',
        hijos: [],
      ),
    ]);
  }
}
