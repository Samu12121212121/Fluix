import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/domain/modelos/comanda.dart';
import 'package:planeag_flutter/domain/modelos/pedido.dart';

void main() {
  group('LineaComanda → LineaPedido (base por unidad)', () {
    test('2 cafés a 1,30 € (IVA 10 %) facturan 2,60 €, no 5,20 €', () {
      const linea = LineaComanda(
        productoId: 'cafe',
        nombre: 'Café solo',
        cantidad: 2,
        precioUnitario: 1.30,
        ivaPorcentaje: 10,
      );
      final pedido = LineaPedido(
        productoId: linea.productoId,
        productoNombre: linea.nombre,
        cantidad: linea.cantidad,
        precioUnitario: linea.baseUnitaria,
        ivaPorcentaje: linea.ivaPorcentaje,
      );
      final base = pedido.subtotal;
      final totalConIva = base * (1 + linea.ivaPorcentaje / 100);
      expect(base, closeTo(linea.baseImponible, 0.0001));
      expect(totalConIva, closeTo(2.60, 0.001));
    });

    test('baseUnitaria × cantidad = baseImponible de la línea', () {
      const linea = LineaComanda(
        productoId: 'x',
        nombre: 'Tostada',
        cantidad: 3,
        precioUnitario: 4.50,
        ivaPorcentaje: 21,
      );
      expect(linea.baseUnitaria * linea.cantidad,
          closeTo(linea.baseImponible, 0.0001));
    });
  });
}
