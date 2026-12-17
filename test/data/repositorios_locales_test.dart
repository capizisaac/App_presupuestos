import 'dart:async';

import 'package:finanzas_offline/data/repositorios_locales.dart';
import 'package:finanzas_offline/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Espera (con timeout) la primera emisión de [stream] que cumpla [condicion].
Future<T> esperar<T>(Stream<T> stream, bool Function(T) condicion) =>
    stream.firstWhere(condicion).timeout(const Duration(seconds: 5));

void main() {
  late RepositoriosLocales repos;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    repos = await RepositoriosLocales.abrir(
      factory: databaseFactoryFfi,
      ruta: inMemoryDatabasePath,
    );
  });

  tearDown(() => repos.cerrar());

  group('Esquema', () {
    test('crea la configuración por defecto (dinámico, \$0)', () async {
      expect(
        await repos.configuracion.obtener(),
        ConfiguracionPresupuesto.porDefecto(),
      );
    });
  });

  group('CategoriaRepository', () {
    test('CRUD completo', () async {
      final comida = await repos.categorias.guardar(
        Categoria(nombre: 'Comida', porcentaje: 35.5),
      );
      expect(comida.id, isNotNull);
      expect(await repos.categorias.obtenerPorId(comida.id!), comida);

      await repos.categorias.guardar(comida.copyWith(porcentaje: 40));
      expect((await repos.categorias.obtenerPorId(comida.id!))!.porcentaje, 40);

      await repos.categorias.eliminar(comida.id!);
      expect(await repos.categorias.obtenerTodas(), isEmpty);
    });

    test('ordena por nombre sin distinguir mayúsculas', () async {
      for (final n in ['servicios', 'Ahorro', 'comida']) {
        await repos.categorias.guardar(Categoria(nombre: n, porcentaje: 10));
      }
      final nombres = (await repos.categorias.obtenerTodas()).map(
        (c) => c.nombre,
      );
      expect(nombres, ['Ahorro', 'comida', 'servicios']);
    });

    test('actualizar un id inexistente lanza EntidadNoEncontrada', () async {
      expect(
        () => repos.categorias.guardar(
          Categoria(id: 999, nombre: 'X', porcentaje: 1),
        ),
        throwsA(isA<EntidadNoEncontradaException>()),
      );
    });

    test('observarTodas emite al suscribirse y tras cada cambio', () async {
      final stream = repos.categorias.observarTodas().asBroadcastStream();
      expect(await esperar(stream, (_) => true), isEmpty);

      final alAgregar = esperar(stream, (l) => l.length == 1);
      final luz = await repos.categorias.guardar(
        Categoria(nombre: 'Luz', porcentaje: 5),
      );
      expect((await alAgregar).single, luz);

      final alEditar = esperar(stream, (l) => l.single.porcentaje == 8);
      await repos.categorias.guardar(luz.copyWith(porcentaje: 8));
      await alEditar;

      final alEliminar = esperar(stream, (l) => l.isEmpty);
      await repos.categorias.eliminar(luz.id!);
      await alEliminar;
    });
  });

  group('TransaccionRepository', () {
    late Categoria comida;
    late Categoria ocio;

    setUp(() async {
      comida = await repos.categorias.guardar(
        Categoria(nombre: 'Comida', porcentaje: 40),
      );
      ocio = await repos.categorias.guardar(
        Categoria(nombre: 'Ocio', porcentaje: 10),
      );
    });

    test('ida y vuelta sin pérdida (centavos y microsegundos)', () async {
      final fecha = DateTime(2026, 12, 14, 9, 41, 12, 345, 678);
      final t = await repos.transacciones.guardar(
        Transaccion.gasto(
          monto: 19.99,
          fecha: fecha,
          categoriaId: comida.id,
          descripcion: 'Supermercado',
        ),
      );
      final leida = await repos.transacciones.obtenerPorId(t.id!);
      expect(leida, t);
      expect(leida!.monto, 19.99);
      expect(leida.fecha, fecha);
    });

    test('filtros por tipo, categoría, rango y límite', () async {
      final ahora = DateTime(2026, 12, 14, 12);
      Future<void> g(double m, DateTime f, Categoria c) => repos.transacciones
          .guardar(Transaccion.gasto(monto: m, fecha: f, categoriaId: c.id));

      await g(10, ahora, comida);
      await g(20, ahora.subtract(const Duration(days: 3)), ocio);
      await g(30, ahora.subtract(const Duration(days: 10)), comida);
      await repos.transacciones.guardar(
        Transaccion.ingreso(
          monto: 900,
          fecha: ahora.subtract(const Duration(days: 1)),
        ),
      );

      Future<List<double>> montos(FiltroTransacciones f) async =>
          (await repos.transacciones.obtener(f)).map((t) => t.monto).toList();

      expect(await montos(const FiltroTransacciones()), [10, 900, 20, 30]);
      expect(await montos(FiltroTransacciones.ultimosDias(7, ahora: ahora)), [
        10,
        900,
        20,
      ]);
      expect(
        await montos(
          FiltroTransacciones.ultimosDias(
            7,
            ahora: ahora,
            tipo: TipoTransaccion.gasto,
          ),
        ),
        [10, 20],
      );
      expect(
        await montos(const FiltroTransacciones(tipo: TipoTransaccion.ingreso)),
        [900],
      );
      expect(await montos(FiltroTransacciones(categoriaId: comida.id)), [
        10,
        30,
      ]);
      expect(await montos(const FiltroTransacciones.recientes(2)), [10, 900]);
      expect(
        await montos(
          FiltroTransacciones(
            desde: ahora.subtract(const Duration(days: 10)),
            hasta: ahora,
          ),
        ),
        [900, 20, 30],
      );
    });

    test(
      'el filtro SQL coincide con el filtro de dominio en memoria',
      () async {
        final base = DateTime(2026, 12, 1);
        for (var i = 0; i < 20; i++) {
          await repos.transacciones.guardar(
            i.isEven
                ? Transaccion.gasto(
                    monto: i + 1,
                    fecha: base.add(Duration(hours: 13 * i)),
                    categoriaId: i % 4 == 0 ? comida.id : ocio.id,
                  )
                : Transaccion.ingreso(
                    monto: i + 1,
                    fecha: base.add(Duration(hours: 13 * i)),
                  ),
          );
        }
        final todas = await repos.transacciones.obtener();
        final filtros = [
          FiltroTransacciones.ultimosDias(3, ahora: DateTime(2026, 12, 8)),
          FiltroTransacciones(
            tipo: TipoTransaccion.gasto,
            categoriaId: ocio.id,
            limite: 3,
          ),
          FiltroTransacciones(
            desde: DateTime(2026, 12, 2),
            hasta: DateTime(2026, 12, 6),
          ),
        ];
        for (final f in filtros) {
          expect(
            await repos.transacciones.obtener(f),
            f.aplicar(todas),
            reason: '$f',
          );
        }
      },
    );

    test('editar y eliminar', () async {
      final t = await repos.transacciones.guardar(
        Transaccion.gasto(monto: 5, fecha: DateTime(2026, 12, 1)),
      );
      await repos.transacciones.guardar(
        t.copyWith(monto: 7.25, categoriaId: ocio.id),
      );
      final editada = await repos.transacciones.obtenerPorId(t.id!);
      expect(editada!.monto, 7.25);
      expect(editada.categoriaId, ocio.id);

      await repos.transacciones.eliminar(t.id!);
      expect(await repos.transacciones.obtenerPorId(t.id!), isNull);
    });

    test('eliminar una categoría deja sus gastos como Sin categoría', () async {
      final t = await repos.transacciones.guardar(
        Transaccion.gasto(
          monto: 12,
          fecha: DateTime(2026, 12, 3),
          categoriaId: ocio.id,
        ),
      );
      final stream = repos.transacciones.observar().asBroadcastStream();
      await esperar(stream, (l) => l.single.categoriaId == ocio.id);

      final alEliminar = esperar(stream, (l) => l.single.categoriaId == null);
      await repos.categorias.eliminar(ocio.id!);
      final lista = await alEliminar;
      expect(lista.single.id, t.id, reason: 'el gasto NO se borra');
    });

    test(
      'observar con filtro reacciona a inserción, edición y borrado',
      () async {
        final stream = repos.transacciones
            .observar(const FiltroTransacciones(tipo: TipoTransaccion.gasto))
            .asBroadcastStream();
        expect(await esperar(stream, (_) => true), isEmpty);

        // Un ingreso no cumple el filtro, pero tampoco rompe el stream.
        await repos.transacciones.guardar(
          Transaccion.ingreso(monto: 100, fecha: DateTime(2026, 12, 1)),
        );

        final alInsertar = esperar(stream, (l) => l.length == 1);
        final g = await repos.transacciones.guardar(
          Transaccion.gasto(monto: 3, fecha: DateTime(2026, 12, 2)),
        );
        expect((await alInsertar).single.monto, 3);

        final alEditar = esperar(stream, (l) => l.single.monto == 4.5);
        await repos.transacciones.guardar(g.copyWith(monto: 4.5));
        await alEditar;

        final alBorrar = esperar(stream, (l) => l.isEmpty);
        await repos.transacciones.eliminar(g.id!);
        await alBorrar;
      },
    );
  });

  group('PlantillaGastoRepository', () {
    test('guarda plantillas sin monto y genera gastos del mes', () async {
      final servicios = await repos.categorias.guardar(
        Categoria(nombre: 'Servicios', porcentaje: 15),
      );
      final agua = await repos.plantillas.guardar(
        PlantillaGasto(
          nombre: 'Agua',
          categoriaId: servicios.id,
          diaRecordatorio: 10,
        ),
      );
      expect(await repos.plantillas.obtenerPorId(agua.id!), agua);

      final gasto = await repos.transacciones.guardar(
        agua.generarGasto(monto: 14.30, fecha: DateTime(2026, 12, 10)),
      );
      expect(gasto.plantillaId, agua.id);
      expect(gasto.categoriaId, servicios.id);

      // Eliminar la plantilla conserva el gasto, desvinculado.
      await repos.plantillas.eliminar(agua.id!);
      final conservado = await repos.transacciones.obtenerPorId(gasto.id!);
      expect(conservado!.plantillaId, isNull);
      expect(conservado.monto, 14.30);
    });

    test('eliminar la categoría deja la plantilla Sin categoría', () async {
      final c = await repos.categorias.guardar(
        Categoria(nombre: 'Internet', porcentaje: 5),
      );
      final p = await repos.plantillas.guardar(
        PlantillaGasto(nombre: 'Internet', categoriaId: c.id),
      );
      final stream = repos.plantillas.observarTodas().asBroadcastStream();
      await esperar(stream, (l) => l.single.categoriaId == c.id);

      final alEliminar = esperar(stream, (l) => l.single.categoriaId == null);
      await repos.categorias.eliminar(c.id!);
      expect((await alEliminar).single.id, p.id);
    });
  });

  group('ConfiguracionRepository', () {
    test('guardar y observar', () async {
      final stream = repos.configuracion.observar().asBroadcastStream();
      await esperar(stream, (c) => c.modoCalculo == ModoCalculo.dinamico);

      final nueva = ConfiguracionPresupuesto(
        modoCalculo: ModoCalculo.proyeccion,
        ingresoProyectado: 1450.75,
      );
      final alGuardar = esperar(stream, (c) => c == nueva);
      await repos.configuracion.guardar(nueva);
      await alGuardar;
      expect(await repos.configuracion.obtener(), nueva);
    });
  });

  test('integración reactiva: el resumen del mes se recalcula solo', () async {
    final periodo = PeriodoPresupuesto.mesDe(DateTime(2026, 12));
    await repos.configuracion.guardar(
      ConfiguracionPresupuesto(ingresoProyectado: 1000),
    );
    final ocio = await repos.categorias.guardar(
      Categoria(nombre: 'Ocio', porcentaje: 10),
    );
    final categorias = await repos.categorias.obtenerTodas();
    final configuracion = await repos.configuracion.obtener();
    const calculadora = CalculadoraPresupuesto();

    final resumenes = repos.transacciones
        .observar(
          FiltroTransacciones(desde: periodo.inicio, hasta: periodo.fin),
        )
        .map(
          (trx) => calculadora.calcular(
            categorias: categorias,
            transacciones: trx,
            configuracion: configuracion,
            periodo: periodo,
          ),
        )
        .asBroadcastStream();

    // Ingreso $0.00: barra activa contra la proyección ($100 para Ocio).
    final inicial = await esperar(resumenes, (_) => true);
    expect(inicial.usaProyeccion, isTrue);
    expect(inicial.categorias.single.limite, closeTo(100, 1e-9));

    // Gasto de $85 → 85 % → advertencia.
    final enAdvertencia = esperar(
      resumenes,
      (r) => r.categorias.single.estado.esAdvertencia,
    );
    await repos.transacciones.guardar(
      Transaccion.gasto(
        monto: 85,
        fecha: DateTime(2026, 12, 2),
        categoriaId: ocio.id,
      ),
    );
    await enAdvertencia;

    // Llega el sueldo de $2000 → tope $200 → 42.5 % → normal.
    final recalculado = esperar(resumenes, (r) => r.ingresosTotales == 2000);
    await repos.transacciones.guardar(
      Transaccion.ingreso(monto: 2000, fecha: DateTime(2026, 12, 5)),
    );
    final r = await recalculado;
    expect(r.usaProyeccion, isFalse);
    expect(r.categorias.single.limite, closeTo(200, 1e-9));
    expect(r.categorias.single.estado, EstadoAlerta.normal);
    expect(r.balanceNeto, 1915);
  });
}
