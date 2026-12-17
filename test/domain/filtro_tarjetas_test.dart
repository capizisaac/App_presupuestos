import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final hoy = DateTime(2026, 12, 14, 12);

  final ingreso = Transaccion.ingreso(id: 1, monto: 100, fecha: hoy);
  final efectivo = Transaccion.gasto(id: 2, monto: 10, fecha: hoy);
  final tc1 = Transaccion.gasto(
    id: 3,
    monto: 20,
    fecha: hoy,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: 1,
  );
  final tc2 = Transaccion.gasto(
    id: 4,
    monto: 30,
    fecha: hoy,
    metodoPago: MetodoPago.tarjetaCredito,
    tarjetaId: 2,
  );
  final pago1 = Transaccion.pagoTarjeta(
    id: 5,
    monto: 15,
    fecha: hoy,
    tarjetaId: 1,
  );
  final todas = [ingreso, efectivo, tc1, tc2, pago1];

  List<int?> ids(FiltroTransacciones f) =>
      f.aplicar(todas).map((t) => t.id).toList();

  group('FiltroMetodoPago', () {
    test('efectivo: ingresos y gastos en efectivo, sin pagos de tarjeta', () {
      expect(
        ids(const FiltroTransacciones(metodo: FiltroMetodoPago.efectivo)),
        [2, 1],
      );
    });

    test('tarjetaCredito: gastos con tarjeta', () {
      expect(
        ids(const FiltroTransacciones(metodo: FiltroMetodoPago.tarjetaCredito)),
        [4, 3],
      );
    });

    test('pagosTarjeta: solo los pagos', () {
      expect(
        ids(const FiltroTransacciones(metodo: FiltroMetodoPago.pagosTarjeta)),
        [5],
      );
    });

    test('sin filtro devuelve todo, más reciente (id mayor) primero', () {
      expect(ids(const FiltroTransacciones()), [5, 4, 3, 2, 1]);
    });
  });

  group('tarjetaId', () {
    test('solo compras y pagos de esa tarjeta', () {
      expect(ids(const FiltroTransacciones(tarjetaId: 1)), [5, 3]);
      expect(ids(const FiltroTransacciones(tarjetaId: 2)), [4]);
      expect(ids(const FiltroTransacciones(tarjetaId: 99)), isEmpty);
    });

    test('se combina con método y tipo', () {
      expect(
        ids(
          const FiltroTransacciones(
            tarjetaId: 1,
            metodo: FiltroMetodoPago.tarjetaCredito,
          ),
        ),
        [3],
      );
      expect(
        ids(
          const FiltroTransacciones(
            tarjetaId: 1,
            tipo: TipoTransaccion.pagoTarjeta,
          ),
        ),
        [5],
      );
    });
  });

  group('copyWith, igualdad y ultimosDias', () {
    test('copyWith agrega y quita método y tarjeta', () {
      const base = FiltroTransacciones();
      final f = base.copyWith(
        metodo: FiltroMetodoPago.pagosTarjeta,
        tarjetaId: 3,
      );
      expect(f.metodo, FiltroMetodoPago.pagosTarjeta);
      expect(f.tarjetaId, 3);
      final limpio = f.copyWith(cualquierMetodo: true, todasLasTarjetas: true);
      expect(limpio, base);
      expect(f, isNot(base));
      expect(f.hashCode, isNot(base.hashCode));
    });

    test(
      'ultimosDias termina al inicio de mañana: incluye todo el día de hoy',
      () {
        final f = FiltroTransacciones.ultimosDias(7, ahora: hoy);
        expect(f.desde, DateTime(2026, 12, 8));
        expect(f.hasta, DateTime(2026, 12, 15));
        final tardeHoy = Transaccion.gasto(
          monto: 1,
          fecha: DateTime(2026, 12, 14, 23, 59, 59),
        );
        final manana = Transaccion.gasto(
          monto: 1,
          fecha: DateTime(2026, 12, 15),
        );
        expect(f.cumple(tardeHoy), isTrue);
        expect(f.cumple(manana), isFalse, reason: 'cuota futura');
      },
    );

    test('las cuotas futuras de un diferido no entran en ultimosDias', () {
      final cuotas = PlanDiferido.desdeTotal(
        montoTotal: 90,
        cuotas: 3,
      ).generar(fecha: hoy, tarjetaId: 1);
      final visibles = FiltroTransacciones.ultimosDias(
        7,
        ahora: hoy,
      ).aplicar(cuotas);
      expect(visibles.map((c) => c.cuotaActual), [1]);
    });

    test('ultimosDias acepta método y tarjeta', () {
      final f = FiltroTransacciones.ultimosDias(
        7,
        ahora: hoy,
        metodo: FiltroMetodoPago.tarjetaCredito,
        tarjetaId: 2,
      );
      expect(f.aplicar(todas), [tc2]);
    });

    test('recientes con hasta excluye lo posterior y limita', () {
      final futura = Transaccion.gasto(
        id: 9,
        monto: 1,
        fecha: DateTime(2027, 1, 1),
      );
      final f = FiltroTransacciones.recientes(
        2,
        hasta: inicioDelDiaSiguiente(hoy),
      );
      expect(f.aplicar([futura, ...todas]).map((t) => t.id), [5, 4]);
    });
  });
}
