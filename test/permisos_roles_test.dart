// Modelo de roles: propietario (solo el dueño de Fluix), admin (dirige una
// empresa), staff (empleados, sin TPV ni clientes). WhatsApp oculto.
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/core/utils/permisos_service.dart';

SesionUsuario _sesion(RolApp rol, {List<String>? modulos, bool plataforma = false}) =>
    SesionUsuario(
      uid: 'u',
      nombre: 'n',
      correo: 'c@d.es',
      empresaId: 'A',
      rol: rol,
      activo: true,
      modulosPersonalizados: modulos,
      esPropietarioPlatforma: plataforma,
    );

void main() {
  group('rolEfectivo', () {
    test('propietario solo con cuenta de plataforma; si no, admin', () {
      expect(rolEfectivo('propietario', esPlataforma: true), 'propietario');
      expect(rolEfectivo('propietario', esPlataforma: false), 'admin');
    });
    test('el resto de roles no cambia', () {
      for (final r in ['admin', 'staff', 'clienteFinal', '']) {
        expect(rolEfectivo(r, esPlataforma: false), r);
        expect(rolEfectivo(r, esPlataforma: true), r);
      }
    });
  });

  group('módulos visibles', () {
    test('admin: TPV sí, WhatsApp no', () {
      final m = _sesion(RolApp.admin).modulosVisibles;
      expect(m, contains('tpv'));
      expect(m, contains('clientes'));
      expect(m, isNot(contains('whatsapp')));
      expect(m, isNot(contains('propietario')));
    });

    test('staff: módulos de trabajo, nunca TPV, clientes ni WhatsApp', () {
      final porDefecto = _sesion(RolApp.staff).modulosVisibles;
      expect(porDefecto, containsAll(['reservas', 'web', 'fichaje']));
      expect(porDefecto, isNot(contains('tpv')));

      final asignados = _sesion(RolApp.staff,
          modulos: ['reservas', 'web', 'tpv', 'clientes', 'whatsapp']).modulosVisibles;
      expect(asignados, ['reservas', 'web']);
    });

    test('propietario: panel de plataforma y todo lo demás', () {
      final s = _sesion(RolApp.propietario, plataforma: true);
      expect(s.esPropietario, isTrue);
      expect(s.esAdmin, isTrue);
      expect(s.modulosVisibles, containsAll(['propietario', 'tpv', 'whatsapp']));
    });
  });
}
