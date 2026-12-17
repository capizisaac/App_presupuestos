import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('por defecto: modo dinámico sin proyección', () {
    final cfg = ConfiguracionPresupuesto.porDefecto();
    expect(cfg.modoCalculo, ModoCalculo.dinamico);
    expect(cfg.ingresoProyectado, 0);
  });

  test('rechaza proyección negativa o no finita', () {
    expect(
      () => ConfiguracionPresupuesto(ingresoProyectado: -1),
      throwsA(isA<ValidacionException>()),
    );
    expect(
      () => ConfiguracionPresupuesto(ingresoProyectado: double.nan),
      throwsA(isA<ValidacionException>()),
    );
  });

  test('redondea la proyección a centavos', () {
    expect(
      ConfiguracionPresupuesto(ingresoProyectado: 1234.567).ingresoProyectado,
      1234.57,
    );
  });

  group('Modo dinámico', () {
    final cfg = ConfiguracionPresupuesto(ingresoProyectado: 1500);

    test('con ingreso real > 0 la base es el ingreso real', () {
      expect(cfg.obtenerBaseCalculo(820.50), 820.50);
      expect(cfg.usaProyeccion(820.50), isFalse);
    });
    test('con ingreso real \$0.00 la base es la proyección', () {
      expect(cfg.obtenerBaseCalculo(0), 1500);
      expect(cfg.usaProyeccion(0), isTrue);
    });
    test('el ingreso real puede ser menor que la proyección', () {
      expect(cfg.obtenerBaseCalculo(300), 300);
    });
  });

  group('Modo proyección', () {
    final cfg = ConfiguracionPresupuesto(
      modoCalculo: ModoCalculo.proyeccion,
      ingresoProyectado: 1500,
    );
    test('la base siempre es la proyección', () {
      expect(cfg.obtenerBaseCalculo(0), 1500);
      expect(cfg.obtenerBaseCalculo(4000), 1500);
      expect(cfg.usaProyeccion(4000), isTrue);
    });
  });

  test('copyWith e igualdad', () {
    final cfg = ConfiguracionPresupuesto(ingresoProyectado: 100);
    final cambiada = cfg.copyWith(modoCalculo: ModoCalculo.proyeccion);
    expect(cambiada.modoCalculo, ModoCalculo.proyeccion);
    expect(cambiada.ingresoProyectado, 100);
    expect(cfg.copyWith(), cfg);
  });
}
