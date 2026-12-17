import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculadora = CalculadoraPresupuesto();
  final periodo = PeriodoPresupuesto.mesDe(DateTime(2026, 12));
  final dia = DateTime(2026, 12, 10);

  final comida = Categoria(id: 1, nombre: 'Comida', porcentaje: 40);
  final servicios = Categoria(id: 2, nombre: 'Servicios', porcentaje: 20);
  final ocio = Categoria(id: 3, nombre: 'Ocio', porcentaje: 10);
  final categorias = [comida, servicios, ocio];

  ResumenPresupuesto calcular(
    List<Transaccion> transacciones, {
    ConfiguracionPresupuesto? configuracion,
  }) => calculadora.calcular(
    categorias: categorias,
    transacciones: transacciones,
    configuracion:
        configuracion ?? ConfiguracionPresupuesto(ingresoProyectado: 1000),
    periodo: periodo,
  );

  EstadoCategoria de(ResumenPresupuesto r, Categoria c) =>
      r.categorias.firstWhere((e) => e.categoria.id == c.id);

  group('Inicio de mes: ingreso \$0.00', () {
    test('sin movimientos las barras están activas contra la proyección', () {
      final r = calcular([]);
      expect(r.ingresosTotales, 0);
      expect(r.balanceNeto, 0);
      expect(r.usaProyeccion, isTrue);
      expect(r.baseCalculo, 1000);
      expect(r.categorias, hasLength(3), reason: 'no desaparecen');
      expect(de(r, comida).limite, closeTo(400, 1e-9));
      expect(de(r, servicios).limite, closeTo(200, 1e-9));
      expect(de(r, comida).estado, EstadoAlerta.normal);
      expect(de(r, comida).progresoBarra, 0);
      expect(r.estadoTotal, EstadoAlerta.normal);
    });

    test('gastos antes del primer ingreso se miden contra la proyección', () {
      final r = calcular([
        Transaccion.gasto(monto: 170, fecha: dia, categoriaId: 2), // 85 %
      ]);
      expect(de(r, servicios).estado, EstadoAlerta.advertencia);
      expect(de(r, servicios).progresoBarra, closeTo(0.85, 1e-9));
      expect(r.balanceNeto, -170);
      expect(r.enDeficit, isTrue);
    });

    test(
      'sin proyección configurada: límites \$0 y cualquier gasto excede',
      () {
        final r = calcular([
          Transaccion.gasto(monto: 1, fecha: dia, categoriaId: 3),
        ], configuracion: ConfiguracionPresupuesto());
        expect(r.baseCalculo, 0);
        expect(de(r, ocio).estado, EstadoAlerta.exceso);
        expect(de(r, ocio).progresoBarra, 1.0);
        expect(de(r, comida).estado, EstadoAlerta.normal);
        expect(r.estadoTotal, EstadoAlerta.exceso);
      },
    );
  });

  group('Modo dinámico con ingresos reales', () {
    final movimientos = [
      Transaccion.ingreso(monto: 1200, fecha: DateTime(2026, 12, 1)),
      Transaccion.ingreso(monto: 300, fecha: DateTime(2026, 12, 15)),
      Transaccion.gasto(monto: 480, fecha: dia, categoriaId: 1), // 80 % de 600
      Transaccion.gasto(monto: 100, fecha: dia, categoriaId: 2), // 33 % de 300
      Transaccion.gasto(
        monto: 150.01,
        fecha: dia,
        categoriaId: 3,
      ), // >100 % de 150
      Transaccion.gasto(monto: 20, fecha: dia), // sin categoría
    ];

    test('la base es la suma de ingresos reales del periodo', () {
      final r = calcular(movimientos);
      expect(r.ingresosTotales, 1500);
      expect(r.baseCalculo, 1500);
      expect(r.usaProyeccion, isFalse);
    });

    test('límites y estados por categoría (normal / 80 % / exceso)', () {
      final r = calcular(movimientos);
      expect(de(r, comida).limite, closeTo(600, 1e-9));
      expect(de(r, comida).estado, EstadoAlerta.advertencia);
      expect(de(r, servicios).limite, closeTo(300, 1e-9));
      expect(de(r, servicios).estado, EstadoAlerta.normal);
      expect(de(r, ocio).limite, closeTo(150, 1e-9));
      expect(de(r, ocio).estado, EstadoAlerta.exceso);
      expect(de(r, ocio).excedente, closeTo(0.01, 1e-9));
      expect(r.categoriasEnExceso.map((e) => e.categoria), [ocio]);
      expect(r.categoriasEnAdvertencia.map((e) => e.categoria), [comida]);
    });

    test('balance neto, gasto total y sin categoría', () {
      final r = calcular(movimientos);
      expect(r.gastosTotales, 750.01);
      expect(r.balanceNeto, closeTo(749.99, 1e-9));
      expect(r.enDeficit, isFalse);
      expect(r.gastoSinCategoria, 20);
      expect(r.proporcionGastoTotal, closeTo(750.01 / 1500, 1e-9));
      expect(r.estadoTotal, EstadoAlerta.normal);
    });

    test('un nuevo ingreso recalcula los topes automáticamente', () {
      final r = calcular([
        ...movimientos,
        Transaccion.ingreso(monto: 500, fecha: dia),
      ]);
      expect(r.baseCalculo, 2000);
      expect(de(r, ocio).limite, closeTo(200, 1e-9));
      expect(de(r, ocio).estado, EstadoAlerta.normal); // 150.01/200 = 75 %
      expect(de(r, comida).estado, EstadoAlerta.normal); // 480/800 = 60 %
    });

    test('editar/eliminar un movimiento cambia el resultado', () {
      final sinOcio = movimientos.where((t) => t.categoriaId != 3).toList();
      expect(de(calcular(sinOcio), ocio).estado, EstadoAlerta.normal);
    });
  });

  test('modo proyección: topes fijos sobre la proyección', () {
    final r = calcular(
      [
        Transaccion.ingreso(monto: 3000, fecha: dia),
        Transaccion.gasto(monto: 120, fecha: dia, categoriaId: 3),
      ],
      configuracion: ConfiguracionPresupuesto(
        modoCalculo: ModoCalculo.proyeccion,
        ingresoProyectado: 1000,
      ),
    );
    expect(r.baseCalculo, 1000);
    expect(r.usaProyeccion, isTrue);
    expect(de(r, ocio).limite, closeTo(100, 1e-9));
    expect(de(r, ocio).estado, EstadoAlerta.exceso);
    expect(r.balanceNeto, 2880);
  });

  test('barra de gasto total: advertencia y exceso frente a la base', () {
    final ingreso = Transaccion.ingreso(monto: 1000, fecha: dia);
    expect(
      calcular([ingreso, Transaccion.gasto(monto: 800, fecha: dia)])
          .estadoTotal,
      EstadoAlerta.advertencia,
    );
    final excedido = calcular([
      ingreso,
      Transaccion.gasto(monto: 1000.01, fecha: dia),
    ]);
    expect(excedido.estadoTotal, EstadoAlerta.exceso);
    expect(excedido.enDeficit, isTrue);
    expect(excedido.progresoGastoTotal, 1.0);
  });

  test('ignora transacciones fuera del periodo', () {
    final r = calcular([
      Transaccion.ingreso(monto: 999, fecha: DateTime(2026, 11, 30, 23, 59)),
      Transaccion.gasto(monto: 50, fecha: DateTime(2027, 1, 1), categoriaId: 1),
      Transaccion.gasto(monto: 10, fecha: dia, categoriaId: 1),
    ]);
    expect(r.ingresosTotales, 0);
    expect(r.gastosTotales, 10);
    expect(de(r, comida).gastado, 10);
  });

  test('gasto con categoría eliminada cuenta como sin categoría', () {
    final r = calcular([
      Transaccion.gasto(monto: 15, fecha: dia, categoriaId: 99),
    ]);
    expect(r.gastoSinCategoria, 15);
    expect(r.categorias.every((e) => e.gastado == 0), isTrue);
  });

  test('suma de muchos centavos no acumula error de coma flotante', () {
    final r = calcular([
      for (var i = 0; i < 10; i++)
        Transaccion.gasto(monto: 0.1, fecha: dia, categoriaId: 1),
    ]);
    expect(de(r, comida).gastado, 1.0);
    expect(r.gastosTotales, 1.0);
  });

  group('Porcentajes asignados', () {
    test('total y disponible', () {
      expect(calcular([]).porcentajeAsignadoTotal, 70);
      expect(calculadora.porcentajeDisponible(categorias), 30);
    });
    test('disponible excluyendo la categoría en edición', () {
      expect(calculadora.porcentajeDisponible(categorias, excluirId: 1), 70);
    });
    test('nunca negativo', () {
      final sobreasignadas = [
        Categoria(id: 1, nombre: 'A', porcentaje: 80),
        Categoria(id: 2, nombre: 'B', porcentaje: 50),
      ];
      expect(calculadora.porcentajeDisponible(sobreasignadas), 0);
    });
  });
}
