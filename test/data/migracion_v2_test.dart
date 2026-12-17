/// Migración de la base v1 (sin tarjetas) a v2, probada sobre un archivo real.
library;

import 'dart:io';

import 'package:finanzas_offline/data/datasources/local/esquema_bd.dart';
import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporal;
  late String ruta;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('finanzas_v1_');
    ruta = p.join(temporal.path, 'finanzas.db');
  });

  tearDown(() async {
    try {
      await temporal.delete(recursive: true);
    } on FileSystemException {
      // En Windows el archivo puede tardar en liberarse; no afecta a la prueba.
    }
  });

  final fecha1 = DateTime(2026, 11, 3, 8, 15, 30, 123, 456);
  final fecha2 = DateTime(2026, 11, 20, 19);
  final fecha3 = DateTime(2026, 12, 1, 7);

  /// Crea una base exactamente como la dejaba la versión 1 de la app.
  Future<void> crearBaseV1() async {
    final db = await databaseFactoryFfi.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          for (final sql in EsquemaBD.crearV1) {
            await db.execute(sql);
          }
        },
      ),
    );
    await db.insert('categorias', {'nombre': 'Comida', 'porcentaje': 40.0});
    await db.insert('categorias', {'nombre': 'Servicios', 'porcentaje': 20.5});
    await db.insert('plantillas_gasto', {
      'nombre': 'Luz',
      'categoria_id': 2,
      'nota': 'Planilla mensual',
      'dia_recordatorio': 10,
    });
    await db.insert('transacciones', {
      'tipo': 'ingreso',
      'monto_centavos': 150000,
      'fecha_us': fecha1.microsecondsSinceEpoch,
      'descripcion': 'Sueldo',
    });
    await db.insert('transacciones', {
      'tipo': 'gasto',
      'monto_centavos': 4599,
      'fecha_us': fecha2.microsecondsSinceEpoch,
      'categoria_id': 1,
      'descripcion': 'Mercado',
    });
    await db.insert('transacciones', {
      'tipo': 'gasto',
      'monto_centavos': 2310,
      'fecha_us': fecha3.microsecondsSinceEpoch,
      'categoria_id': 2,
      'plantilla_id': 1,
      'descripcion': 'Luz',
    });
    // Un movimiento borrado: su id (4) no debe reutilizarse tras migrar.
    final borrado = await db.insert('transacciones', {
      'tipo': 'gasto',
      'monto_centavos': 100,
      'fecha_us': fecha3.microsecondsSinceEpoch,
    });
    expect(borrado, 4);
    await db.delete('transacciones', where: 'id = ?', whereArgs: [borrado]);
    await db.update('configuracion', {
      'modo_calculo': 'proyeccion',
      'ingreso_proyectado_centavos': 90000,
    });
    expect(await db.getVersion(), 1);
    await db.close();
  }

  /// Conexión directa para inspeccionar o insertar filas a mano.
  Future<Database> abrirCruda({bool claves = true}) =>
      databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          onConfigure: (db) =>
              db.execute('PRAGMA foreign_keys = ${claves ? 'ON' : 'OFF'}'),
        ),
      );

  group('Migración v1 → v2 (archivo temporal)', () {
    test(
      'abre, migra a la versión actual y conserva todos los datos',
      () async {
        await crearBaseV1();
        final repos = await RepositoriosLocales.abrir(
          factory: databaseFactoryFfi,
          ruta: ruta,
        );

        final movs = await repos.transacciones.obtener();
        expect(movs, hasLength(3));
        final porDescripcion = {for (final t in movs) t.descripcion: t};
        expect(porDescripcion['Sueldo']!.tipo, TipoTransaccion.ingreso);
        expect(porDescripcion['Sueldo']!.monto, 1500);
        expect(porDescripcion['Sueldo']!.fecha, fecha1);
        expect(porDescripcion['Mercado']!.monto, 45.99);
        expect(porDescripcion['Mercado']!.categoriaId, 1);
        expect(porDescripcion['Luz']!.monto, 23.10);
        expect(porDescripcion['Luz']!.plantillaId, 1);
        expect(porDescripcion['Luz']!.categoriaId, 2);

        await repos.cerrar();
        final db = await abrirCruda();
        expect(await db.getVersion(), EsquemaBD.version);
        // v1 → v2 → v3 en una sola apertura.
        expect(EsquemaBD.version, 3);
        await db.close();
      },
    );

    test(
      'todo lo anterior queda como efectivo, sin tarjeta ni cuotas',
      () async {
        await crearBaseV1();
        final repos = await RepositoriosLocales.abrir(
          factory: databaseFactoryFfi,
          ruta: ruta,
        );
        for (final t in await repos.transacciones.obtener()) {
          expect(t.metodoPago, MetodoPago.efectivo, reason: '$t');
          expect(t.tarjetaId, isNull);
          expect(t.totalCuotas, 1);
          expect(t.cuotaActual, 1);
          expect(t.grupoDiferidoId, isNull);
          expect(t.esDiferido, isFalse);
        }
        expect(await repos.tarjetas.obtenerTodas(), isEmpty);

        final totales = await repos.transacciones.obtenerTotales();
        final saldos = const CalculadoraSaldos().calcular(totales);
        expect(saldos.efectivoDisponible, closeTo(1430.91, 1e-9));
        expect(saldos.deudaTotal, 0);
        expect(saldos.balanceNetoReal, saldos.efectivoDisponible);
        await repos.cerrar();
      },
    );

    test('categorías, plantillas y configuración quedan intactas', () async {
      await crearBaseV1();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      expect(await repos.categorias.obtenerTodas(), [
        Categoria(id: 1, nombre: 'Comida', porcentaje: 40),
        Categoria(id: 2, nombre: 'Servicios', porcentaje: 20.5),
      ]);
      expect(await repos.plantillas.obtenerTodas(), [
        PlantillaGasto(
          id: 1,
          nombre: 'Luz',
          categoriaId: 2,
          nota: 'Planilla mensual',
          diaRecordatorio: 10,
        ),
      ]);
      expect(
        await repos.configuracion.obtener(),
        ConfiguracionPresupuesto(
          modoCalculo: ModoCalculo.proyeccion,
          ingresoProyectado: 900,
        ),
      );
      await repos.cerrar();
    });

    test(
      'un id borrado antes de migrar no se reutiliza (AUTOINCREMENT)',
      () async {
        await crearBaseV1();
        final repos = await RepositoriosLocales.abrir(
          factory: databaseFactoryFfi,
          ruta: ruta,
        );
        final nueva = await repos.transacciones.guardar(
          Transaccion.gasto(monto: 5, fecha: fecha3, categoriaId: 1),
        );
        expect(nueva.id, greaterThan(4), reason: 'el id 4 se borró en v1');
        expect(nueva.id, 5);
        await repos.cerrar();
      },
    );

    test('reabrir la base ya migrada no la altera', () async {
      await crearBaseV1();
      var repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      final antes = await repos.transacciones.obtener();
      await repos.cerrar();
      repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      expect(await repos.transacciones.obtener(), antes);
      await repos.cerrar();
    });

    test('lo migrado y lo nuevo conviven: tarjeta, diferido y pago', () async {
      await crearBaseV1();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      final visa = await repos.tarjetas.guardar(
        TarjetaCredito(
          nombre: 'Visa',
          cupoTotal: 2000,
          diaCorte: 5,
          diaPago: 20,
        ),
      );
      await repos.transacciones.reemplazar(
        nuevas: PlanDiferido.desdeTotal(
          montoTotal: 100,
          cuotas: 3,
        ).generar(fecha: fecha3, tarjetaId: visa.id!, categoriaId: 1),
      );
      await repos.transacciones.guardar(
        Transaccion.pagoTarjeta(monto: 40, fecha: fecha3, tarjetaId: visa.id!),
      );
      final saldos = const CalculadoraSaldos().calcular(
        await repos.transacciones.obtenerTotales(),
      );
      expect(saldos.deudaDe(visa.id), 60);
      expect(saldos.efectivoDisponible, closeTo(1390.91, 1e-9));
      await repos.cerrar();
    });

    test('el esquema migrado equivale al de una base nueva', () async {
      await crearBaseV1();
      final migrada = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      await migrada.cerrar();
      final nueva = p.join(temporal.path, 'nueva.db');
      final base = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: nueva,
      );
      await base.cerrar();

      Future<Map<String, List<String>>> columnas(String archivo) async {
        final db = await databaseFactoryFfi.openDatabase(archivo);
        final resultado = <String, List<String>>{};
        for (final tabla in [
          'transacciones',
          'tarjetas_credito',
          'categorias',
          'plantillas_gasto',
          'configuracion',
        ]) {
          final info = await db.rawQuery('PRAGMA table_info($tabla)');
          resultado[tabla] = [
            for (final c in info)
              '${c['name']}:${c['type']}:${c['notnull']}:${c['dflt_value']}:'
                  '${c['pk']}',
          ];
        }
        final indices = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name LIKE 'idx_%' ORDER BY name",
        );
        resultado['indices'] = [for (final i in indices) i['name'] as String];
        await db.close();
        return resultado;
      }

      expect(await columnas(ruta), await columnas(nueva));
    });

    test('las claves foráneas están activas tras migrar', () async {
      await crearBaseV1();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      // Borrar la categoría "Comida" deja NULL en lo migrado y en lo nuevo.
      final nuevo = await repos.transacciones.guardar(
        Transaccion.gasto(monto: 8, fecha: fecha3, categoriaId: 1),
      );
      await repos.categorias.eliminar(1);

      final mercado = (await repos.transacciones.obtener()).firstWhere(
        (t) => t.descripcion == 'Mercado',
      );
      expect(mercado.categoriaId, isNull, reason: 'fila migrada de v1');
      expect(
        (await repos.transacciones.obtenerPorId(nuevo.id!))!.categoriaId,
        isNull,
      );
      expect(
        (await repos.transacciones.obtener())
            .firstWhere((t) => t.descripcion == 'Luz')
            .categoriaId,
        2,
        reason: 'la otra categoría no se toca',
      );

      // Borrar la plantilla también deja NULL.
      await repos.plantillas.eliminar(1);
      expect(
        (await repos.transacciones.obtener())
            .firstWhere((t) => t.descripcion == 'Luz')
            .plantillaId,
        isNull,
      );
      await repos.cerrar();
    });

    test('una tarjeta con movimientos no se borra a mano (RESTRICT)', () async {
      await crearBaseV1();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      final visa = await repos.tarjetas.guardar(
        TarjetaCredito(nombre: 'Visa', diaCorte: 5, diaPago: 20),
      );
      await repos.transacciones.guardar(
        Transaccion.gasto(
          monto: 10,
          fecha: fecha3,
          metodoPago: MetodoPago.tarjetaCredito,
          tarjetaId: visa.id,
        ),
      );
      await repos.cerrar();

      final db = await abrirCruda();
      await expectLater(
        db.delete('tarjetas_credito', where: 'id = ?', whereArgs: [visa.id]),
        throwsA(isA<DatabaseException>()),
      );
      expect(await db.query('tarjetas_credito'), hasLength(1));
      await db.close();
    });
  });

  group('CHECK de SQLite rechazan filas imposibles insertadas a mano', () {
    late Database db;

    Map<String, Object?> fila({
      String tipo = 'gasto',
      int monto = 1000,
      String metodo = 'efectivo',
      Object? categoria,
      Object? tarjeta,
      int totalCuotas = 1,
      int cuotaActual = 1,
      Object? grupo,
    }) => {
      'tipo': tipo,
      'monto_centavos': monto,
      'fecha_us': fecha3.microsecondsSinceEpoch,
      'categoria_id': categoria,
      'metodo_pago': metodo,
      'tarjeta_id': tarjeta,
      'total_cuotas': totalCuotas,
      'cuota_actual': cuotaActual,
      'grupo_diferido_id': grupo,
    };

    setUp(() async {
      await crearBaseV1();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      await repos.tarjetas.guardar(
        TarjetaCredito(nombre: 'Visa', diaCorte: 5, diaPago: 20),
      );
      await repos.cerrar();
      db = await abrirCruda();
    });

    tearDown(() => db.close());

    Future<void> rechaza(String motivo, Map<String, Object?> datos) async {
      final antes = (await db.query('transacciones')).length;
      await expectLater(
        db.insert('transacciones', datos),
        throwsA(isA<DatabaseException>()),
        reason: motivo,
      );
      expect(
        (await db.query('transacciones')).length,
        antes,
        reason: 'no debe quedar fila: $motivo',
      );
    }

    test('control: las filas válidas sí entran', () async {
      await db.insert('transacciones', fila());
      await db.insert(
        'transacciones',
        fila(metodo: 'tarjetaCredito', tarjeta: 1),
      );
      await db.insert('transacciones', fila(tipo: 'pagoTarjeta', tarjeta: 1));
      await db.insert(
        'transacciones',
        fila(
          metodo: 'tarjetaCredito',
          tarjeta: 1,
          totalCuotas: 3,
          cuotaActual: 2,
          grupo: 'g',
        ),
      );
      await db.insert('transacciones', fila(tipo: 'ingreso'));
    });

    test('tipo y método desconocidos', () async {
      await rechaza('tipo inexistente', fila(tipo: 'regalo'));
      await rechaza('método inexistente', fila(metodo: 'bitcoin'));
    });

    test('monto cero o negativo', () async {
      await rechaza('monto 0', fila(monto: 0));
      await rechaza('monto negativo', fila(monto: -5));
    });

    test('categoría solo en gastos', () async {
      await rechaza(
        'ingreso con categoría',
        fila(tipo: 'ingreso', categoria: 1),
      );
      await rechaza(
        'pago de tarjeta con categoría',
        fila(tipo: 'pagoTarjeta', tarjeta: 1, categoria: 1),
      );
    });

    test('el método tarjeta solo existe en gastos', () async {
      await rechaza(
        'ingreso con tarjeta',
        fila(tipo: 'ingreso', metodo: 'tarjetaCredito', tarjeta: 1),
      );
      await rechaza(
        'pago de tarjeta con método tarjeta',
        fila(tipo: 'pagoTarjeta', metodo: 'tarjetaCredito', tarjeta: 1),
      );
    });

    test('tarjeta_id coherente con el método y el tipo', () async {
      await rechaza('gasto TC sin tarjeta', fila(metodo: 'tarjetaCredito'));
      await rechaza('gasto en efectivo con tarjeta', fila(tarjeta: 1));
      await rechaza(
        'ingreso con tarjeta_id',
        fila(tipo: 'ingreso', tarjeta: 1),
      );
      await rechaza('pago de tarjeta sin tarjeta', fila(tipo: 'pagoTarjeta'));
    });

    test('tarjeta o categoría inexistente (clave foránea)', () async {
      await rechaza('tarjeta 99', fila(metodo: 'tarjetaCredito', tarjeta: 99));
      await rechaza('categoría 99', fila(categoria: 99));
    });

    test('cuotas fuera de rango o incoherentes', () async {
      await rechaza(
        '0 cuotas',
        fila(metodo: 'tarjetaCredito', tarjeta: 1, totalCuotas: 0),
      );
      await rechaza(
        '61 cuotas',
        fila(
          metodo: 'tarjetaCredito',
          tarjeta: 1,
          totalCuotas: 61,
          cuotaActual: 1,
          grupo: 'g',
        ),
      );
      await rechaza(
        'cuota actual 0',
        fila(
          metodo: 'tarjetaCredito',
          tarjeta: 1,
          totalCuotas: 3,
          cuotaActual: 0,
          grupo: 'g',
        ),
      );
      await rechaza(
        'cuota 4 de 3',
        fila(
          metodo: 'tarjetaCredito',
          tarjeta: 1,
          totalCuotas: 3,
          cuotaActual: 4,
          grupo: 'g',
        ),
      );
      await rechaza(
        'diferido en efectivo',
        fila(totalCuotas: 3, cuotaActual: 1, grupo: 'g'),
      );
    });

    test('grupo diferido solo cuando hay más de una cuota', () async {
      await rechaza(
        'diferido sin grupo',
        fila(metodo: 'tarjetaCredito', tarjeta: 1, totalCuotas: 3),
      );
      await rechaza(
        'corriente con grupo',
        fila(metodo: 'tarjetaCredito', tarjeta: 1, grupo: 'g'),
      );
    });

    test('tarjetas: nombre vacío, cupo y días imposibles', () async {
      Map<String, Object?> tarjeta({
        String nombre = 'X',
        Object? cupo,
        int corte = 1,
        int pago = 1,
      }) => {
        'nombre': nombre,
        'cupo_centavos': cupo,
        'dia_corte': corte,
        'dia_pago': pago,
      };
      await db.insert('tarjetas_credito', tarjeta(cupo: 100000));
      for (final (motivo, datos) in [
        ('nombre vacío', tarjeta(nombre: '   ')),
        ('cupo 0', tarjeta(cupo: 0)),
        ('cupo negativo', tarjeta(cupo: -1)),
        ('corte 0', tarjeta(corte: 0)),
        ('corte 32', tarjeta(corte: 32)),
        ('pago 0', tarjeta(pago: 0)),
        ('pago 32', tarjeta(pago: 32)),
      ]) {
        await expectLater(
          db.insert('tarjetas_credito', datos),
          throwsA(isA<DatabaseException>()),
          reason: motivo,
        );
      }
    });
  });
}
