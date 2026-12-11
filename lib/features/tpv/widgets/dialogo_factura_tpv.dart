import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../domain/modelos/pedido.dart';
import '../../../domain/modelos/factura.dart';
import '../../../services/tpv_facturacion_service.dart';
import '../../../services/pdf_service.dart';
import '../../../services/email_service.dart';

/// Diálogo post-cobro: pregunta si se desea generar factura y, si sí,
/// genera la factura automáticamente y muestra la vista de factura generada.
class DialogoFacturaTpv {
  static Future<void> mostrar({
    required BuildContext context,
    required String empresaId,
    required Pedido pedido,
    String? terminalId,
  }) async {
    final quiere = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.receipt_long, color: Color(0xFF0F5E57)),
          SizedBox(width: 10),
          Text('¿Generar factura?', style: TextStyle(fontSize: 17)),
        ]),
        content: const Text(
          '¿Desea emitir una factura para esta venta?',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, continuar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F5E57)),
            child: const Text('Sí, generar factura'),
          ),
        ],
      ),
    );

    if (quiere != true || !context.mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _FormularioFacturaDialog(
        empresaId: empresaId,
        pedido: pedido,
        terminalId: terminalId,
      ),
    );
  }
}

class _FormularioFacturaDialog extends StatefulWidget {
  final String empresaId;
  final Pedido pedido;
  final String? terminalId;

  const _FormularioFacturaDialog({
    required this.empresaId,
    required this.pedido,
    this.terminalId,
  });

  @override
  State<_FormularioFacturaDialog> createState() => _FormularioFacturaDialogState();
}

class _FormularioFacturaDialogState extends State<_FormularioFacturaDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nombreCtrl;
  late TextEditingController _emailCtrl;
  final _nifCtrl = TextEditingController();
  bool _generando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nombreCtrl = TextEditingController(
        text: _esNombreDeCliente(widget.pedido.clienteNombre)
            ? widget.pedido.clienteNombre
            : '');
    _emailCtrl = TextEditingController(text: widget.pedido.clienteCorreo ?? '');
  }

  /// En el TPV el pedido se guarda con el nombre de la mesa ("Mesa 3") o
  /// "Caja rápida": eso no es un cliente y no debe salir como razón social.
  static bool _esNombreDeCliente(String nombre) {
    final n = nombre.trim().toLowerCase();
    if (n.isEmpty) return false;
    const noClientes = {'caja rápida', 'caja rapida', 'caja directa', 'mesa', 'pago parcial'};
    if (noClientes.contains(n)) return false;
    return !n.startsWith('mesa ');
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _emailCtrl.dispose();
    _nifCtrl.dispose();
    super.dispose();
  }

  Future<void> _generar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _generando = true;
      _error = null;
    });
    try {
      final svc = TpvFacturacionService();
      final config = await svc.obtenerConfig(widget.empresaId);
      final emailOverride = _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim();
      final resultado = await svc.generarFacturaPorPedido(
        empresaId: widget.empresaId,
        pedido: widget.pedido,
        config: config,
        usuarioNombre: FirebaseAuth.instance.currentUser?.displayName ?? 'TPV',
        terminalId: widget.terminalId,
        clienteNombreOverride: _nombreCtrl.text.trim(),
        clienteEmailOverride: emailOverride,
        clienteNifOverride:
            _nifCtrl.text.trim().isEmpty ? null : _nifCtrl.text.trim(),
      );
      final factura = resultado.factura;

      // Envío automático de email si está habilitado en config
      final emailDestino = emailOverride ?? factura.clienteCorreo;
      if (config.enviarPorEmailAuto && emailDestino != null && emailDestino.isNotEmpty) {
        try {
          final pdfBytes = await PdfService.generarFacturaPdfDinamico(
            factura, widget.empresaId);
          await EmailService.enviarFactura(
            destinatario: emailDestino,
            pdfBytes: pdfBytes,
            numeroFactura: factura.numeroFactura,
            total: factura.total,
            empresaId: widget.empresaId,
            nombreCliente: factura.clienteNombre,
          );
        } catch (_) {} // No bloquear el flujo si falla el email
      }

      if (!mounted) return;
      // Cerrar el formulario y mostrar la vista de factura generada
      Navigator.pop(context);
      await showDialog(
        context: context,
        builder: (ctx) => _DialogoFacturaGenerada(
          factura: factura,
          empresaId: widget.empresaId,
          verifactuError: resultado.verifactuError,
          mensajeVerifactu: resultado.mensajeVerifactu,
        ),
      );
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _generando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(children: [
        Icon(Icons.receipt_long, color: Color(0xFF0F5E57)),
        SizedBox(width: 10),
        Text('Datos de la factura', style: TextStyle(fontSize: 17)),
      ]),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF4F2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.point_of_sale, size: 16, color: Color(0xFF0F5E57)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                    'Ticket #${widget.pedido.numeroTicket}  ·  ${widget.pedido.total.toStringAsFixed(2).replaceAll('.', ',')} €  ·  ${widget.pedido.metodoPago.name}',
                    style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF0F5E57),
                        fontWeight: FontWeight.w600),
                  )),
                ]),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre / Razón social *',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Campo obligatorio' : null,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nifCtrl,
                decoration: const InputDecoration(
                  labelText: 'NIF / CIF (obligatorio para empresa)',
                  hintText: 'Ej: B12345678 · 12345678A',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.characters,
                // Revalida al escribir: el error desaparece en cuanto el NIF es correcto.
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null; // opcional
                  final nif = v.trim().toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
                  // Formato básico: NIF (8d+1l), CIF (1l+7d+1d/l), NIE (X/Y/Z+7d+1l)
                  final valido = RegExp(
                      r'^([A-Z]\d{7}[A-Z0-9]|\d{8}[A-Z]|[XYZ]\d{7}[A-Z])$')
                      .hasMatch(nif);
                  if (!valido) return 'Formato inválido (ej: B12345678 o 12345678A)';
                  // DNI / NIE: comprobar la letra de control
                  if (RegExp(r'^(\d{8}|[XYZ]\d{7})[A-Z]$').hasMatch(nif)) {
                    final num = int.parse(nif
                        .substring(0, 8)
                        .replaceFirst('X', '0')
                        .replaceFirst('Y', '1')
                        .replaceFirst('Z', '2'));
                    const letras = 'TRWAGMYFPDXBNJZSQVHLCKE';
                    if (letras[num % 23] != nif[8]) {
                      return 'La letra no corresponde a ese número';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email (opcional)',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.emailAddress,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Colors.red.shade700, fontSize: 12)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _generando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _generando ? null : _generar,
          icon: _generando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.receipt_long, size: 16),
          label: Text(_generando ? 'Generando…' : 'Generar factura'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F5E57)),
        ),
      ],
    );
  }
}

/// Vista de factura generada: tarjeta limpia con líneas, totales y dos botones.
class _DialogoFacturaGenerada extends StatefulWidget {
  final Factura factura;
  final String empresaId;
  final bool verifactuError;
  final String mensajeVerifactu;

  const _DialogoFacturaGenerada({
    required this.factura,
    required this.empresaId,
    this.verifactuError = false,
    this.mensajeVerifactu = '',
  });

  @override
  State<_DialogoFacturaGenerada> createState() => _DialogoFacturaGeneradaState();
}

class _DialogoFacturaGeneradaState extends State<_DialogoFacturaGenerada> {
  bool _enviando = false;

  Future<void> _verPdf() async {
    await PdfService.verFacturaPdf(context, widget.factura, widget.empresaId);
  }

  Future<void> _enviarEmail() async {
    // Si no hay email registrado, preguntar al usuario
    String? destino = widget.factura.clienteCorreo;
    if (destino == null || destino.isEmpty) {
      destino = await _pedirEmail();
      if (destino == null || destino.isEmpty) return; // el usuario canceló
    }

    setState(() => _enviando = true);
    try {
      debugPrint('📧 [EMAIL] Generando PDF para envío a $destino...');
      final pdfBytes = await PdfService.generarFacturaPdfDinamico(
        widget.factura,
        widget.empresaId,
      );
      debugPrint('📧 [EMAIL] PDF generado (${pdfBytes.length} bytes). Llamando a Cloud Function...');

      await EmailService.enviarFactura(
        destinatario: destino,
        pdfBytes: pdfBytes,
        numeroFactura: widget.factura.numeroFactura,
        total: widget.factura.total,
        empresaId: widget.empresaId,
        nombreCliente: widget.factura.clienteNombre,
      );
      debugPrint('📧 [EMAIL] ✅ Email enviado correctamente a $destino');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Factura enviada a $destino'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e, stack) {
      debugPrint('📧 [EMAIL] ❌ Error: $e');
      debugPrint('📧 [EMAIL] Stack: $stack');
      if (!mounted) return;
      // Mostrar diálogo con error completo para poder diagnosticar
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Row(children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text('Error al enviar email', style: TextStyle(fontSize: 16)),
          ]),
          content: SingleChildScrollView(
            child: SelectableText(
              e.toString(),
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  /// Muestra un diálogo para que el cajero introduzca el email destino.
  /// Devuelve el email introducido, o null si el usuario canceló.
  Future<String?> _pedirEmail() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
      scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.email_outlined, color: Color(0xFF0F5E57)),
          SizedBox(width: 10),
          Text('¿A qué email enviamos?', style: TextStyle(fontSize: 16)),
        ]),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          textInputAction: TextInputAction.send,
          onSubmitted: (v) {
            final email = v.trim();
            if (_esEmailValido(email)) Navigator.pop(ctx, email);
          },
          decoration: const InputDecoration(
            labelText: 'Email del cliente',
            hintText: 'cliente@ejemplo.com',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.alternate_email),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F5E57)),
            onPressed: () {
              final email = ctrl.text.trim();
              if (_esEmailValido(email)) {
                Navigator.pop(ctx, email);
              } else {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Introduce un email válido'),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            },
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  static bool _esEmailValido(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

  @override
  Widget build(BuildContext context) {
    final f = widget.factura;
    const primario = Color(0xFF0F5E57);
    const fondo = Color(0xFFF5F7FA);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: MediaQuery.of(context).size.width > 540 ? 480 : double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ────────────────────────────────────────────────
            Container(
              color: primario,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.numeroFactura,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatDate(f.fechaEmision),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withOpacity(0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'AUTO',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ────────────────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Datos del cliente
                    Text(
                      'Cliente: ${f.clienteNombre}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    if (f.datosFiscales?.nif != null)
                      Text(
                        'NIF: ${f.datosFiscales!.nif}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    const SizedBox(height: 12),
                    Divider(color: Colors.grey.shade200, height: 1),
                    const SizedBox(height: 10),

                    // Líneas
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Descripcion',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey,
                                  letterSpacing: 0.5)),
                        ),
                        const SizedBox(
                          width: 72,
                          child: Text('Base',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey)),
                        ),
                        const SizedBox(
                          width: 68,
                          child: Text('IVA',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey)),
                        ),
                        const SizedBox(
                          width: 72,
                          child: Text('Total',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ...f.lineas.map((l) {
                      final iva = l.importeIva;
                      final base = l.subtotalSinIva;
                      final total = l.subtotalConIva;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.descripcion,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: Text(
                                '${base.toStringAsFixed(2)} €',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'monospace'),
                              ),
                            ),
                            SizedBox(
                              width: 68,
                              child: Text(
                                '${iva.toStringAsFixed(2)} €',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'monospace',
                                    color: Colors.grey.shade600),
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: Text(
                                '${total.toStringAsFixed(2)} €',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w600,
                                    color: primario),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    const SizedBox(height: 10),
                    Divider(color: Colors.grey.shade200, height: 1),
                    const SizedBox(height: 8),

                    // Totales
                    _TotalRow(label: 'Base imponible', value: f.subtotal),
                    _TotalRow(label: 'IVA', value: f.totalIva),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: Colors.grey.shade200)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('TOTAL',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w800)),
                          Text(
                            '${f.total.toStringAsFixed(2)} €',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: primario,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Meta
                    Padding(
                      padding: EdgeInsets.only(bottom: widget.verifactuError ? 8 : 16),
                      child: Text(
                        '${f.metodoPago?.name ?? "Efectivo"}  ·  ${_formatDate(f.fechaEmision)}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      ),
                    ),

                    // Banner VeriFactu si hubo error
                    if (widget.verifactuError)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.warning_amber_rounded,
                                  size: 16, color: Colors.orange.shade700),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'VeriFactu: la factura se ha guardado pero no pudo registrarse en la AEAT. '
                                  'Accede al detalle de la factura para reintentarlo.',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.orange.shade800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Footer con botones ─────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: fondo,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _verPdf,
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                      label: const Text('Ver PDF'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(color: Colors.grey.shade300),
                        foregroundColor: Colors.grey.shade700,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _enviando ? null : _enviarEmail,
                      icon: _enviando
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_outlined, size: 16),
                      label: Text(_enviando ? 'Enviando…' : 'Enviar por email'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: primario,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _TotalRow extends StatelessWidget {
  final String label;
  final double value;
  const _TotalRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          Text(
            '${value.toStringAsFixed(2)} €',
            style: TextStyle(
                fontSize: 12,
                fontFamily: 'monospace',
                color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
