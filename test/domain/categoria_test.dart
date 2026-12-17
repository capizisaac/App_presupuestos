import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final comida = Categoria(id: 1, nombre: 'Comida', porcentaje: 30);

  group('Validación', () {
    test('recorta espacios del nombre', () {
      expect(Categoria(nombre: '  Luz  ', porcentaje: 5).nombre, 'Luz');
    });
    test('rechaza nombre vacío', () {
      expect(
        () => Categoria(nombre: '   ', porcentaje: 10),
        throwsA(isA<ValidacionException>()),
      );
    });
    for (final p in [-0.01, 100.01, double.nan, double.infinity]) {
      test('rechaza porcentaje $p', () {
        expect(
          () => Categoria(nombre: 'X', porcentaje: p),
          throwsA(isA<ValidacionException>()),
        );
      });
    }
    test('acepta los extremos 0 % y 100 %', () {
      expect(Categoria(nombre: 'A', porcentaje: 0).porcentaje, 0);
      expect(Categoria(nombre: 'B', porcentaje: 100).porcentaje, 100);
    });
  });

  group('calcularLimite (cálculo porcentual dinámico)', () {
    test('30 % de \$1000 = \$300', () {
      expect(comida.calcularLimite(1000), closeTo(300, 1e-9));
    });
    test('porcentaje fraccionario: 33.33 % de \$1500 = \$499.95', () {
      final c = Categoria(nombre: 'Varios', porcentaje: 33.33);
      expect(c.calcularLimite(1500), closeTo(499.95, 1e-9));
    });
    test('el límite se recalcula al cambiar la base (sin valores fijos)', () {
      expect(comida.calcularLimite(800), closeTo(240, 1e-9));
      expect(comida.calcularLimite(1200), closeTo(360, 1e-9));
    });
    test('base \$0.00 → límite \$0.00', () {
      expect(comida.calcularLimite(0), 0);
    });
    test('base negativa se trata como \$0.00', () {
      expect(comida.calcularLimite(-500), 0);
    });
  });

  group('calcularLimiteSegunModo', () {
    test('dinámico con ingreso real usa el ingreso real', () {
      final cfg = ConfiguracionPresupuesto(ingresoProyectado: 1500);
      expect(comida.calcularLimiteSegunModo(cfg, 2000), closeTo(600, 1e-9));
    });
    test('dinámico con ingreso \$0.00 usa la proyección base', () {
      final cfg = ConfiguracionPresupuesto(ingresoProyectado: 1500);
      expect(comida.calcularLimiteSegunModo(cfg, 0), closeTo(450, 1e-9));
    });
    test('dinámico con ingreso \$0.00 y sin proyección → límite \$0.00', () {
      final cfg = ConfiguracionPresupuesto();
      expect(comida.calcularLimiteSegunModo(cfg, 0), 0);
    });
    test('modo proyección ignora el ingreso real', () {
      final cfg = ConfiguracionPresupuesto(
        modoCalculo: ModoCalculo.proyeccion,
        ingresoProyectado: 1000,
      );
      expect(comida.calcularLimiteSegunModo(cfg, 5000), closeTo(300, 1e-9));
      expect(comida.calcularLimiteSegunModo(cfg, 0), closeTo(300, 1e-9));
    });
  });

  group('obtenerEstadoAlerta (límite \$300 = 30 % de \$1000)', () {
    EstadoAlerta estado(double gasto) =>
        comida.obtenerEstadoAlerta(gasto, 1000);

    test('\$0 → normal', () => expect(estado(0), EstadoAlerta.normal));
    test('\$239.99 (79.99 %) → normal', () {
      expect(estado(239.99), EstadoAlerta.normal);
    });
    test('\$240 (80 %) → advertencia', () {
      expect(estado(240), EstadoAlerta.advertencia);
    });
    test('\$300 (100 %) → advertencia', () {
      expect(estado(300), EstadoAlerta.advertencia);
    });
    test('\$300.01 (>100 %) → exceso', () {
      expect(estado(300.01), EstadoAlerta.exceso);
    });
  });

  group('Ingreso = \$0.00 al inicio de mes', () {
    final cfg = ConfiguracionPresupuesto(ingresoProyectado: 1000);

    test('la barra sigue activa contra la proyección (no bloqueada)', () {
      expect(
        comida.obtenerEstadoAlertaSegunModo(0, cfg, 0),
        EstadoAlerta.normal,
      );
      expect(comida.calcularProporcionConsumida(150, 1000), closeTo(0.5, 1e-9));
      expect(
        comida.obtenerEstadoAlertaSegunModo(250, cfg, 0),
        EstadoAlerta.advertencia,
      );
      expect(
        comida.obtenerEstadoAlertaSegunModo(301, cfg, 0),
        EstadoAlerta.exceso,
      );
    });

    test('al llegar el primer ingreso se recalcula contra el ingreso real', () {
      // Con proyección $1000 → límite $300 → $250 = 83 % (advertencia).
      expect(
        comida.obtenerEstadoAlertaSegunModo(250, cfg, 0),
        EstadoAlerta.advertencia,
      );
      // Llega un ingreso real de $2000 → límite $600 → $250 = 41 % (normal).
      expect(
        comida.obtenerEstadoAlertaSegunModo(250, cfg, 2000),
        EstadoAlerta.normal,
      );
    });

    test('sin proyección, cualquier gasto con ingreso \$0.00 es exceso', () {
      final sinProyeccion = ConfiguracionPresupuesto();
      expect(
        comida.obtenerEstadoAlertaSegunModo(0, sinProyeccion, 0),
        EstadoAlerta.normal,
      );
      expect(
        comida.obtenerEstadoAlertaSegunModo(1, sinProyeccion, 0),
        EstadoAlerta.exceso,
      );
    });
  });

  test('el límite se evalúa en centavos, igual que se muestra', () {
    // 30 % de \$333.32 = \$99.996, que en pantalla es $100.00.
    expect(comida.calcularLimite(333.32), 100.00);
    expect(
      comida.obtenerEstadoAlerta(100, 333.32),
      EstadoAlerta.advertencia,
      reason: 'gastar \$100.00 de \$100.00 no es exceso',
    );
    expect(comida.obtenerEstadoAlerta(100.01, 333.32), EstadoAlerta.exceso);
  });

  test('calcularRestante puede ser negativo al exceder', () {
    expect(comida.calcularRestante(100, 1000), closeTo(200, 1e-9));
    expect(comida.calcularRestante(350, 1000), closeTo(-50, 1e-9));
  });

  test('copyWith y igualdad por valor', () {
    final editada = comida.copyWith(porcentaje: 25);
    expect(editada.porcentaje, 25);
    expect(editada.id, comida.id);
    expect(editada.nombre, comida.nombre);
    expect(comida.copyWith(), comida);
    expect(comida.copyWith().hashCode, comida.hashCode);
  });
}
