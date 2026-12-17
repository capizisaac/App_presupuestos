import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fecha = DateTime(2026, 12, 14, 10, 30);

  group('Validación', () {
    for (final monto in [0.0, -5.0, 0.004, double.nan, double.infinity]) {
      test('rechaza monto $monto', () {
        expect(
          () => Transaccion.gasto(monto: monto, fecha: fecha),
          throwsA(isA<ValidacionException>()),
        );
      });
    }

    test('redondea el monto a centavos', () {
      expect(Transaccion.gasto(monto: 12.345, fecha: fecha).monto, 12.35);
      expect(Transaccion.gasto(monto: 0.1 + 0.2, fecha: fecha).monto, 0.3);
    });

    test('un ingreso no puede tener categoría', () {
      expect(
        () => Transaccion(
          tipo: TipoTransaccion.ingreso,
          monto: 100,
          fecha: fecha,
          categoriaId: 1,
        ),
        throwsA(isA<ValidacionException>()),
      );
    });

    test('un gasto puede no tener categoría (Sin categoría)', () {
      expect(Transaccion.gasto(monto: 5, fecha: fecha).categoriaId, isNull);
    });
  });

  test('montoConSigno y tipo', () {
    final g = Transaccion.gasto(monto: 20, fecha: fecha, categoriaId: 1);
    final i = Transaccion.ingreso(monto: 500, fecha: fecha);
    expect(g.esGasto, isTrue);
    expect(g.montoConSigno, -20);
    expect(i.esIngreso, isTrue);
    expect(i.montoConSigno, 500);
  });

  group('copyWith (edición rápida)', () {
    final gasto = Transaccion.gasto(
      id: 7,
      monto: 45.5,
      fecha: fecha,
      categoriaId: 3,
      descripcion: 'Luz',
      plantillaId: 2,
    );

    test('editar monto conserva el resto', () {
      final e = gasto.copyWith(monto: 52.1);
      expect(e.monto, 52.1);
      expect(e.id, 7);
      expect(e.categoriaId, 3);
      expect(e.plantillaId, 2);
    });

    test('cambiar a ingreso limpia categoría y plantilla', () {
      final e = gasto.copyWith(tipo: TipoTransaccion.ingreso);
      expect(e.esIngreso, isTrue);
      expect(e.categoriaId, isNull);
      expect(e.plantillaId, isNull);
    });

    test('limpiarCategoria deja el gasto como Sin categoría', () {
      expect(gasto.copyWith(limpiarCategoria: true).categoriaId, isNull);
    });

    test('igualdad por valor', () {
      expect(gasto.copyWith(), gasto);
      expect(gasto.copyWith().hashCode, gasto.hashCode);
      expect(gasto.copyWith(monto: 1), isNot(gasto));
    });
  });
}
