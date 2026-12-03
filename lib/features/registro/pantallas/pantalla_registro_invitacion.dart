import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/fluix_app_bar.dart';
import '../../dashboard/pantallas/pantalla_dashboard.dart';

/// Aceptar una invitación de empleado (deep link fluixcrm://invite?token=XXX).
///
/// Sirve tanto si el correo es nuevo como si ya tenía cuenta en Fluix (por
/// ejemplo, de cliente en Explorar): en ese caso se entra con su contraseña.
/// La unión a la empresa la hace el servidor (`aceptarInvitacion`).
class PantallaRegistroInvitacion extends StatefulWidget {
  final String token;
  const PantallaRegistroInvitacion({super.key, required this.token});

  @override
  State<PantallaRegistroInvitacion> createState() => _PantallaRegistroInvitacionState();
}

class _PantallaRegistroInvitacionState extends State<PantallaRegistroInvitacion> {
  final _formKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _fn = FirebaseFunctions.instanceFor(region: 'europe-west1');

  bool _cargando = true;
  bool _guardando = false;
  bool _obscure = true;
  /// true: el correo ya tiene cuenta → iniciar sesión en vez de crearla.
  bool _yaTengoCuenta = false;
  String? _error;
  Map<String, dynamic>? _inv;

  String get _email => (_inv?['email'] ?? '').toString();
  bool get _sesionConEseCorreo =>
      FirebaseAuth.instance.currentUser?.email?.toLowerCase() == _email.toLowerCase();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final r = await _fn.httpsCallable('verInvitacion').call({'token': widget.token});
      final d = Map<String, dynamic>.from(r.data as Map);
      setState(() {
        if (d['usada'] == true) {
          _error = 'Esta invitación ya se ha usado.';
        } else if (d['caducada'] == true) {
          _error = 'La invitación ha caducado. Pide que te la reenvíen.';
        } else {
          _inv = d;
        }
        _cargando = false;
      });
    } on FirebaseFunctionsException catch (e) {
      setState(() {
        _error = e.code == 'not-found' ? 'Invitación no válida.' : (e.message ?? 'No se pudo cargar la invitación');
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = 'No se pudo cargar la invitación: $e';
        _cargando = false;
      });
    }
  }

  Future<void> _aceptar() async {
    if (!_sesionConEseCorreo && !_formKey.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final auth = FirebaseAuth.instance;
      if (!_sesionConEseCorreo) {
        if (auth.currentUser != null) await auth.signOut();
        if (_yaTengoCuenta) {
          await auth.signInWithEmailAndPassword(email: _email, password: _passwordCtrl.text);
        } else {
          await auth.createUserWithEmailAndPassword(email: _email, password: _passwordCtrl.text);
        }
      }
      await _fn.httpsCallable('aceptarInvitacion').call({
        'token': widget.token,
        'nombre': _nombreCtrl.text.trim(),
      });
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const PantallaDashboard()),
        (_) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        // Ya tenía cuenta: pasar a «iniciar sesión» con su contraseña.
        setState(() {
          _yaTengoCuenta = true;
          _guardando = false;
        });
        _aviso('Este correo ya tiene cuenta en Fluix. Entra con tu contraseña para unirte.');
        return;
      }
      setState(() => _guardando = false);
      _aviso(switch (e.code) {
        'wrong-password' || 'invalid-credential' => 'Contraseña incorrecta.',
        'weak-password' => 'La contraseña debe tener al menos 6 caracteres.',
        'too-many-requests' => 'Demasiados intentos. Prueba en unos minutos.',
        _ => e.message ?? 'Error: ${e.code}',
      }, error: true);
    } on FirebaseFunctionsException catch (e) {
      setState(() => _guardando = false);
      _aviso(e.message ?? 'No se pudo aceptar la invitación', error: true);
    } catch (e) {
      setState(() => _guardando = false);
      _aviso('Error: $e', error: true);
    }
  }

  void _aviso(String t, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t), backgroundColor: error ? Colors.red[700] : null),
      );

  Future<void> _recuperar() async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _email);
      _aviso('Te hemos enviado un correo para cambiar la contraseña.');
    } catch (e) {
      _aviso('No se pudo enviar: $e', error: true);
    }
  }

  InputDecoration _deco(String label, IconData icono, {Widget? sufijo}) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icono),
        suffixIcon: sufijo,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const FluixAppBar(titulo: 'Unirte al equipo', showLeading: true),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.error_outline, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                    ]),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Form(key: _formKey, child: _formulario()),
                    ),
                  ),
                ),
    );
  }

  Widget _formulario() {
    final rol = _inv!['rol'] == 'admin' ? 'administrador' : 'empleado';
    final empresa = (_inv!['empresaNombre'] ?? 'la empresa').toString();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Te han invitado a $empresa como $rol',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text('Correo: $_email', style: TextStyle(color: Colors.grey[600])),
      const SizedBox(height: 24),
      if (_sesionConEseCorreo)
        Text('Ya has iniciado sesión con este correo. Pulsa para unirte.',
            style: TextStyle(color: Colors.grey[700]))
      else ...[
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Soy nuevo'), icon: Icon(Icons.person_add_alt_1)),
            ButtonSegment(value: true, label: Text('Ya tengo cuenta'), icon: Icon(Icons.login)),
          ],
          selected: {_yaTengoCuenta},
          onSelectionChanged: (s) => setState(() => _yaTengoCuenta = s.first),
        ),
        const SizedBox(height: 20),
        if (!_yaTengoCuenta) ...[
          TextFormField(
            controller: _nombreCtrl,
            decoration: _deco('Tu nombre', Icons.person_outline),
            validator: (v) => (v ?? '').trim().isEmpty ? 'El nombre es obligatorio' : null,
          ),
          const SizedBox(height: 16),
        ],
        TextFormField(
          controller: _passwordCtrl,
          obscureText: _obscure,
          decoration: _deco(
            _yaTengoCuenta ? 'Tu contraseña de Fluix' : 'Elige una contraseña',
            Icons.lock_outline,
            sufijo: IconButton(
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          validator: (v) {
            if ((v ?? '').isEmpty) return 'La contraseña es obligatoria';
            if (!_yaTengoCuenta && v!.length < 6) return 'Mínimo 6 caracteres';
            return null;
          },
        ),
        if (_yaTengoCuenta)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: _recuperar, child: const Text('¿Olvidaste la contraseña?')),
          ),
      ],
      const SizedBox(height: 24),
      SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: _guardando ? null : _aceptar,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1976D2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _guardando
              ? const SizedBox(height: 20, width: 20,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : Text(_sesionConEseCorreo || _yaTengoCuenta ? 'Unirme al equipo' : 'Crear cuenta y unirme',
                  style: const TextStyle(fontSize: 16)),
        ),
      ),
    ]);
  }
}
