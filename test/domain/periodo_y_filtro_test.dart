import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PeriodoPresupuesto', () {
    test('mes calendario semiabierto', () {
      final p = PeriodoPresupuesto.mesDe(DateTime(2026, 12, 14, 18));
      expect(p.inicio, DateTime(2026, 12, 1));
      expect(p.fin, DateTime(2027, 1, 1));
      expect(p.contiene(DateTime(2026, 12, 1)), isTrue);
      expect(p.contiene(DateTime(2026, 12, 31, 23, 59, 59)), isTrue);
      expect(p.contiene(DateTime(2027, 1, 1)), isFalse);
      expect(p.contiene(DateTime(2026, 11, 30, 23, 59)), isFalse);
    });

    test('anterior y siguiente cruzan el año', () {
      final enero = PeriodoPresupuesto.mesDe(DateTime(2027, 1, 10));
      expect(enero.anterior, PeriodoPresupuesto.mesDe(DateTime(2026, 12)));
      expect(enero.siguiente.inicio, DateTime(2027, 2, 1));
    });

    test('rechaza fin <= inicio', () {
      expect(
        () => PeriodoPresupuesto(
          inicio: DateTime(2026, 2),
          fin: DateTime(2026, 2),
        ),
        throwsArgumentError,
      );
    });
  });

  group('FiltroTransacciones', () {
    final ahora = DateTime(2026, 12, 14, 15);
    Transaccion gasto(DateTime f, {int? cat, int? id}) =>
        Transaccion.gasto(id: id, monto: 1, fecha: f, categoriaId: cat);
    Transaccion ingreso(DateTime f) => Transaccion.ingreso(monto: 1, fecha: f);

    test(
      'ultimosDias(7) incluye hoy y los 6 días previos desde medianoche',
      () {
        final f = FiltroTransacciones.ultimosDias(7, ahora: ahora);
        expect(f.desde, DateTime(2026, 12, 8));
        expect(f.cumple(gasto(DateTime(2026, 12, 8))), isTrue);
        expect(f.cumple(gasto(DateTime(2026, 12, 7, 23, 59))), isFalse);
        expect(f.cumple(gasto(ahora)), isTrue);
      },
    );

    test('ultimosDias cruza el mes', () {
      final f = FiltroTransacciones.ultimosDias(7, ahora: DateTime(2027, 1, 3));
      expect(f.desde, DateTime(2026, 12, 28));
    });

    test('ultimosDias rechaza 0', () {
      expect(() => FiltroTransacciones.ultimosDias(0), throwsArgumentError);
    });

    test('filtro por tipo', () {
      const soloGastos = FiltroTransacciones(tipo: TipoTransaccion.gasto);
      const soloIngresos = FiltroTransacciones(tipo: TipoTransaccion.ingreso);
      expect(soloGastos.cumple(gasto(ahora)), isTrue);
      expect(soloGastos.cumple(ingreso(ahora)), isFalse);
      expect(soloIngresos.cumple(ingreso(ahora)), isTrue);
      expect(const FiltroTransacciones().cumple(ingreso(ahora)), isTrue);
    });

    test('filtro por categoría', () {
      const f = FiltroTransacciones(categoriaId: 3);
      expect(f.cumple(gasto(ahora, cat: 3)), isTrue);
      expect(f.cumple(gasto(ahora, cat: 4)), isFalse);
      expect(f.cumple(gasto(ahora)), isFalse);
    });

    test('hasta es exclusivo', () {
      final f = FiltroTransacciones(hasta: DateTime(2026, 12, 14));
      expect(f.cumple(gasto(DateTime(2026, 12, 13, 23, 59))), isTrue);
      expect(f.cumple(gasto(DateTime(2026, 12, 14))), isFalse);
    });

    test('aplicar ordena del más reciente al más antiguo y limita', () {
      final lista = [
        gasto(DateTime(2026, 12, 1), id: 1),
        gasto(DateTime(2026, 12, 10), id: 2),
        gasto(DateTime(2026, 12, 10), id: 3),
        gasto(DateTime(2026, 12, 5), id: 4),
      ];
      final r = const FiltroTransacciones.recientes(3).aplicar(lista);
      expect(r.map((t) => t.id), [3, 2, 4]);
    });

    test('copyWith permite quitar criterios', () {
      const f = FiltroTransacciones(
        tipo: TipoTransaccion.gasto,
        categoriaId: 2,
      );
      final todos = f.copyWith(todosLosTipos: true, todasLasCategorias: true);
      expect(todos, const FiltroTransacciones());
    });
  });
}
