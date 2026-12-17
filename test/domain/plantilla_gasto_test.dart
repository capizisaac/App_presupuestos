import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final luz = PlantillaGasto(id: 4, nombre: 'Luz', categoriaId: 2);

  test('no tiene monto fijo: genera el gasto con el monto del mes', () {
    final fecha = DateTime(2026, 12, 5);
    final enero = luz.generarGasto(monto: 18.40, fecha: fecha);
    final febrero = luz.generarGasto(monto: 23.15, fecha: fecha);

    expect(enero.esGasto, isTrue);
    expect(enero.monto, 18.40);
    expect(febrero.monto, 23.15);
    expect(enero.categoriaId, 2);
    expect(enero.plantillaId, 4);
    expect(enero.descripcion, 'Luz');
    expect(enero.fecha, fecha);
    expect(enero.id, isNull, reason: 'aún no persistido: requiere confirmar');
  });

  test('descripción personalizable', () {
    final g = luz.generarGasto(
      monto: 10,
      fecha: DateTime(2026),
      descripcion: 'Luz casa',
    );
    expect(g.descripcion, 'Luz casa');
  });

  test('monto inválido al generar el gasto lanza ValidacionException', () {
    expect(
      () => luz.generarGasto(monto: 0, fecha: DateTime(2026)),
      throwsA(isA<ValidacionException>()),
    );
  });

  test('validaciones de nombre y día de recordatorio', () {
    expect(
      () => PlantillaGasto(nombre: ' '),
      throwsA(isA<ValidacionException>()),
    );
    expect(
      () => PlantillaGasto(nombre: 'Agua', diaRecordatorio: 0),
      throwsA(isA<ValidacionException>()),
    );
    expect(
      () => PlantillaGasto(nombre: 'Agua', diaRecordatorio: 32),
      throwsA(isA<ValidacionException>()),
    );
    expect(
      PlantillaGasto(nombre: 'Agua', diaRecordatorio: 15).diaRecordatorio,
      15,
    );
  });

  test('copyWith', () {
    expect(luz.copyWith(limpiarCategoria: true).categoriaId, isNull);
    expect(luz.copyWith(nombre: 'Energía').nombre, 'Energía');
    expect(luz.copyWith(), luz);
  });
}
