/// Deudas en SQLite: repositorio, totales, filtros y migración v2 → v3.
library;

import 'dart:io';

import 'package:finanzas_offline/data/datasources/local/esquema_bd.dart';
import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  final dia = DateTime(2026, 12, 10, 12);

  group('DeudaRepository', () {
    late RepositoriosLocales repos;

    setUp(() async {
      repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: inMemoryDatabasePath,
      );
    });

    tearDown(() => repos.cerrar());

    Future<SaldosActuales> saldos() async => const CalculadoraSaldos().calcular(
      await repos.transacciones.obtenerTotales(),
    );

    test('crear guarda la deuda y su préstamo en efectivo', () async {
      final d = await repos.deudas.crear(
        Deuda(
          nombre: 'Banco',
          acreedor: TipoAcreedor.banco,
          diaPago: 10,
          cuotaMensual: 85.5,
          fechaLimite: DateTime(2027, 12, 31),
        ),
        monto: 1000,
        recibidoEnEfectivo: true,
        fecha: dia,
      );
      expect(d.id, isNotNull);
      expect(await repos.deudas.obtenerPorId(d.id!), d, reason: 'ida y vuelta');
      final movs = await repos.transacciones.obtener();
      expect(movs.single.tipo, TipoTransaccion.prestamoRecibido);
      expect(movs.single.deudaId, d.id);
      final s = await saldos();
      expect(s.efectivoDisponible, 1000);
      expect(s.saldoDeDeuda(d.id), 1000);
      expect(s.balanceNetoReal, 0);
    });

    test('una deuda que ya se tenía no toca el efectivo', () async {
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Tío Juan'),
        monto: 300,
        recibidoEnEfectivo: false,
        fecha: dia,
      );
      expect(
        (await repos.transacciones.obtener()).single.tipo,
        TipoTransaccion.cargoDeuda,
      );
      final s = await saldos();
      expect(s.efectivoDisponible, 0);
      expect(s.saldoDeDeuda(d.id), 300);
    });

    test('si el monto no es válido no queda la deuda a medias', () async {
      await expectLater(
        repos.deudas.crear(
          Deuda(nombre: 'Tío'),
          monto: 0,
          recibidoEnEfectivo: false,
          fecha: dia,
        ),
        throwsA(isA<ValidacionException>()),
      );
      expect(await repos.deudas.obtenerTodas(), isEmpty);
      expect(await repos.transacciones.obtener(), isEmpty);
    });

    test('guardar edita los datos sin tocar los movimientos', () async {
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Tio'),
        monto: 300,
        recibidoEnEfectivo: false,
        fecha: dia,
      );
      await repos.deudas.guardar(d.copyWith(nombre: 'Tío Juan', diaPago: 5));
      final editada = await repos.deudas.obtenerPorId(d.id!);
      expect(editada!.nombre, 'Tío Juan');
      expect(editada.diaPago, 5);
      expect(await repos.transacciones.obtener(), hasLength(1));
      await expectLater(
        repos.deudas.guardar(Deuda(id: 999, nombre: 'X')),
        throwsA(isA<EntidadNoEncontradaException>()),
      );
    });

    test('abonos y aumentos por deuda en los totales y filtros', () async {
      final banco = await repos.deudas.crear(
        Deuda(nombre: 'Banco'),
        monto: 1000,
        recibidoEnEfectivo: true,
        fecha: dia,
      );
      final tio = await repos.deudas.crear(
        Deuda(nombre: 'Tío'),
        monto: 200,
        recibidoEnEfectivo: false,
        fecha: dia,
      );
      Future<void> registrar(TipoTransaccion tipo, double monto, Deuda d) =>
          repos.transacciones.guardar(
            Transaccion.deDeuda(
              tipo: tipo,
              monto: monto,
              fecha: dia,
              deudaId: d.id!,
            ),
          );
      await registrar(TipoTransaccion.abonoDeuda, 250, banco);
      await registrar(TipoTransaccion.abonoDeuda, 100, banco);
      await registrar(TipoTransaccion.cargoDeuda, 15, banco);
      await registrar(TipoTransaccion.abonoDeuda, 50, tio);
      await repos.transacciones.guardar(
        Transaccion.ingreso(monto: 500, fecha: dia),
      );

      final s = await saldos();
      expect(s.saldoDeDeuda(banco.id), 665);
      expect(s.saldoDeDeuda(tio.id), 150);
      expect(s.efectivoDisponible, 1000 - 350 - 50 + 500);
      expect(s.balanceNetoReal, s.efectivoDisponible - 665 - 150);

      expect(
        await repos.transacciones.obtener(
          FiltroTransacciones(deudaId: banco.id),
        ),
        hasLength(4),
      );
      expect(
        await repos.transacciones.obtener(
          const FiltroTransacciones(metodo: FiltroMetodoPago.deudas),
        ),
        hasLength(6),
      );
      expect(
        await repos.transacciones.obtener(
          const FiltroTransacciones(metodo: FiltroMetodoPago.efectivo),
        ),
        hasLength(1),
        reason: 'solo el ingreso',
      );
      expect(await repos.deudas.contarMovimientos(banco.id!), 4);
    });

    test('eliminar con movimientos exige confirmarlo', () async {
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Tío'),
        monto: 200,
        recibidoEnEfectivo: true,
        fecha: dia,
      );
      await expectLater(
        repos.deudas.eliminar(d.id!),
        throwsA(isA<ValidacionException>()),
      );
      expect(await repos.deudas.obtenerTodas(), hasLength(1));
      expect(await repos.transacciones.obtener(), hasLength(1));

      await repos.deudas.eliminar(d.id!, conMovimientos: true);
      expect(await repos.deudas.obtenerTodas(), isEmpty);
      expect(await repos.transacciones.obtener(), isEmpty);
      expect((await saldos()).efectivoDisponible, 0);
    });

    test('los streams reaccionan al crear y al abonar', () async {
      final deudas = <List<Deuda>>[];
      final saldos = <double>[];
      final s1 = repos.deudas.observarTodas().listen(deudas.add);
      final s2 = repos.transacciones.observarTotales().listen(
        (t) =>
            saldos.add(const CalculadoraSaldos().calcular(t).saldoDeDeuda(1)),
      );
      addTearDown(() async {
        await s1.cancel();
        await s2.cancel();
      });
      Future<void> pausa() =>
          Future<void>.delayed(const Duration(milliseconds: 100));

      await pausa();
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Banco'),
        monto: 100,
        recibidoEnEfectivo: false,
        fecha: dia,
      );
      await pausa();
      expect(deudas.last, [d]);
      expect(saldos.last, 100);
      await repos.transacciones.guardar(
        Transaccion.deDeuda(
          tipo: TipoTransaccion.abonoDeuda,
          monto: 40,
          fecha: dia,
          deudaId: d.id!,
        ),
      );
      await pausa();
      expect(saldos.last, 60);
    });
  });

  group('Migración v2 → v3 (archivo temporal)', () {
    late Directory temporal;
    late String ruta;

    setUp(() async {
      temporal = await Directory.systemTemp.createTemp('finanzas_v2_');
      ruta = p.join(temporal.path, 'finanzas.db');
    });

    tearDown(() async {
      try {
        await temporal.delete(recursive: true);
      } on FileSystemException {
        // En Windows el archivo puede tardar en liberarse.
      }
    });

    final fecha = DateTime(2026, 11, 3, 8, 15, 30, 123, 456);

    /// Base como la dejaba la versión 1.0.0 (esquema v2), con tarjeta,
    /// diferido, pago y un movimiento borrado.
    Future<void> crearBaseV2() async {
      final db = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            for (final sql in [
              ...EsquemaBD.crearV1,
              ...EsquemaBD.migraciones[2]!,
            ]) {
              await db.execute(sql);
            }
          },
        ),
      );
      await db.insert('categorias', {'nombre': 'Comida', 'porcentaje': 40.0});
      await db.insert('tarjetas_credito', {
        'nombre': 'Visa',
        'dia_corte': 5,
        'dia_pago': 15,
      });
      final filas = <Map<String, Object?>>[
        {'tipo': 'ingreso', 'monto_centavos': 150000, 'descripcion': 'Sueldo'},
        {
          'tipo': 'gasto',
          'monto_centavos': 4599,
          'categoria_id': 1,
          'descripcion': 'Mercado',
        },
        for (var c = 1; c <= 3; c++)
          {
            'tipo': 'gasto',
            'monto_centavos': 10000,
            'metodo_pago': 'tarjetaCredito',
            'tarjeta_id': 1,
            'total_cuotas': 3,
            'cuota_actual': c,
            'grupo_diferido_id': 'g1',
            'descripcion': 'TV',
          },
        {'tipo': 'pagoTarjeta', 'monto_centavos': 5000, 'tarjeta_id': 1},
      ];
      for (final f in filas) {
        await db.insert('transacciones', {
          ...f,
          'fecha_us': fecha.microsecondsSinceEpoch,
        });
      }
      final borrado = await db.insert('transacciones', {
        'tipo': 'ingreso',
        'monto_centavos': 100,
        'fecha_us': fecha.microsecondsSinceEpoch,
      });
      await db.delete('transacciones', where: 'id = ?', whereArgs: [borrado]);
      expect(await db.getVersion(), 2);
      await db.close();
    }

    test('conserva movimientos, tarjetas, cuotas y saldos', () async {
      await crearBaseV2();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      final movs = await repos.transacciones.obtener();
      expect(movs, hasLength(6));
      expect(movs.every((t) => t.deudaId == null), isTrue);
      expect(movs.every((t) => t.fecha == fecha), isTrue);
      final tv = movs.where((t) => t.descripcion == 'TV').toList();
      expect(tv.map((t) => t.cuotaActual).toSet(), {1, 2, 3});
      expect(tv.every((t) => t.esConTarjeta && t.tarjetaId == 1), isTrue);

      final s = const CalculadoraSaldos().calcular(
        await repos.transacciones.obtenerTotales(),
      );
      expect(s.efectivoDisponible, 1500 - 45.99 - 50);
      expect(s.deudaDe(1), 300 - 50);
      expect(s.saldoPorDeuda, isEmpty);

      // Ya se pueden registrar deudas, y el id borrado no se reutiliza.
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Banco'),
        monto: 100,
        recibidoEnEfectivo: true,
        fecha: fecha,
      );
      final nuevo = (await repos.transacciones.obtener(
        FiltroTransacciones(deudaId: d.id),
      )).single;
      expect(nuevo.id, 8);
      await repos.cerrar();

      final db = await databaseFactoryFfi.openDatabase(ruta);
      expect(await db.getVersion(), 3);
      final indices = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' "
        "AND tbl_name = 'transacciones' AND name LIKE 'idx_%'",
      );
      expect(indices.map((f) => f['name']).toSet(), {
        'idx_trx_fecha',
        'idx_trx_categoria',
        'idx_trx_plantilla',
        'idx_trx_tarjeta',
        'idx_trx_grupo',
        'idx_trx_deuda',
      });
      await db.close();
    });

    test('SQLite rechaza movimientos de deuda incoherentes', () async {
      await crearBaseV2();
      final repos = await RepositoriosLocales.abrir(
        factory: databaseFactoryFfi,
        ruta: ruta,
      );
      final d = await repos.deudas.crear(
        Deuda(nombre: 'Banco'),
        monto: 100,
        recibidoEnEfectivo: false,
        fecha: fecha,
      );
      await repos.cerrar();

      final db = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      Future<void> insertar(Map<String, Object?> fila) =>
          db.insert('transacciones', {
            'monto_centavos': 100,
            'fecha_us': fecha.microsecondsSinceEpoch,
            ...fila,
          });
      final imposibles = <String, Map<String, Object?>>{
        'abono sin deuda': {'tipo': 'abonoDeuda'},
        'gasto con deuda': {'tipo': 'gasto', 'deuda_id': d.id},
        'abono con categoría': {
          'tipo': 'abonoDeuda',
          'deuda_id': d.id,
          'categoria_id': 1,
        },
        'abono con tarjeta': {
          'tipo': 'abonoDeuda',
          'deuda_id': d.id,
          'metodo_pago': 'tarjetaCredito',
          'tarjeta_id': 1,
        },
        'deuda inexistente': {'tipo': 'abonoDeuda', 'deuda_id': 999},
        'tipo desconocido': {'tipo': 'regalo', 'deuda_id': d.id},
      };
      for (final MapEntry(key: caso, value: fila) in imposibles.entries) {
        await expectLater(
          insertar(fila),
          throwsA(isA<DatabaseException>()),
          reason: caso,
        );
      }
      // Y no se puede borrar una deuda con movimientos por debajo de la app.
      await expectLater(
        db.delete('deudas', where: 'id = ?', whereArgs: [d.id]),
        throwsA(isA<DatabaseException>()),
      );
      await db.close();
    });
  });
}
