import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EstadoAlerta.evaluar (límite \$100)', () {
    EstadoAlerta evaluar(double gasto) =>
        EstadoAlerta.evaluar(gasto: gasto, limite: 100);

    test('sin gasto → normal', () => expect(evaluar(0), EstadoAlerta.normal));
    test('79.99 % → normal', () => expect(evaluar(79.99), EstadoAlerta.normal));
    test(
      '80 % exacto → advertencia',
      () => expect(evaluar(80), EstadoAlerta.advertencia),
    );
    test(
      '99.99 % → advertencia',
      () => expect(evaluar(99.99), EstadoAlerta.advertencia),
    );
    test(
      '100 % exacto (límite alcanzado, no superado) → advertencia',
      () => expect(evaluar(100), EstadoAlerta.advertencia),
    );
    test(
      '100.01 % → exceso',
      () => expect(evaluar(100.01), EstadoAlerta.exceso),
    );
    test('250 % → exceso', () => expect(evaluar(250), EstadoAlerta.exceso));
  });

  group('EstadoAlerta con límite \$0.00', () {
    test('sin gasto → normal', () {
      expect(EstadoAlerta.evaluar(gasto: 0, limite: 0), EstadoAlerta.normal);
    });
    test('cualquier gasto → exceso', () {
      expect(EstadoAlerta.evaluar(gasto: 0.01, limite: 0), EstadoAlerta.exceso);
    });
    test('proporción infinita con gasto y límite 0', () {
      expect(
        EstadoAlerta.proporcionConsumida(gasto: 5, limite: 0),
        double.infinity,
      );
    });
  });

  test('umbral del 80 % es robusto a coma flotante', () {
    // 0.1 + 0.7 = 0.7999999999999999 en IEEE-754.
    expect(
      EstadoAlerta.evaluar(gasto: 0.1 + 0.7, limite: 1),
      EstadoAlerta.advertencia,
    );
  });

  test('getters de conveniencia', () {
    expect(EstadoAlerta.normal.esNormal, isTrue);
    expect(EstadoAlerta.advertencia.esAdvertencia, isTrue);
    expect(EstadoAlerta.exceso.esExceso, isTrue);
    expect(EstadoAlerta.exceso.esNormal, isFalse);
  });
}
