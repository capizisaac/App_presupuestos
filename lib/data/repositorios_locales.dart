import 'package:sqflite/sqflite.dart';

import '../domain/domain.dart';
import 'datasources/local/app_database.dart';
import 'datasources/local/categoria_local_datasource.dart';
import 'datasources/local/configuracion_local_datasource.dart';
import 'datasources/local/plantilla_gasto_local_datasource.dart';
import 'datasources/local/transaccion_local_datasource.dart';
import 'repositories/categoria_repository_impl.dart';
import 'repositories/configuracion_repository_impl.dart';
import 'repositories/deuda_repository_impl.dart';
import 'repositories/plantilla_gasto_repository_impl.dart';
import 'repositories/tarjeta_credito_repository_impl.dart';
import 'repositories/transaccion_repository_impl.dart';

/// Raíz de composición de la capa de datos.
///
/// Abre la base local y construye los repositorios concretos, exponiéndolos
/// solo a través de sus contratos de dominio (Inversión de Dependencias).
class RepositoriosLocales {
  RepositoriosLocales._(this._baseDatos)
    : categorias = CategoriaRepositoryImpl(
        CategoriaLocalDataSource(_baseDatos.db),
        _baseDatos.notificador,
      ),
      transacciones = TransaccionRepositoryImpl(
        TransaccionLocalDataSource(_baseDatos.db),
        _baseDatos.notificador,
      ),
      plantillas = PlantillaGastoRepositoryImpl(
        PlantillaGastoLocalDataSource(_baseDatos.db),
        _baseDatos.notificador,
      ),
      configuracion = ConfiguracionRepositoryImpl(
        ConfiguracionLocalDataSource(_baseDatos.db),
        _baseDatos.notificador,
      ),
      tarjetas = TarjetaCreditoRepositoryImpl(
        _baseDatos.db,
        _baseDatos.notificador,
      ),
      deudas = DeudaRepositoryImpl(_baseDatos.db, _baseDatos.notificador);

  static Future<RepositoriosLocales> abrir({
    DatabaseFactory? factory,
    String? ruta,
  }) async => RepositoriosLocales._(
    await AppDatabase.abrir(factory: factory, ruta: ruta),
  );

  final AppDatabase _baseDatos;

  final CategoriaRepository categorias;
  final TransaccionRepository transacciones;
  final PlantillaGastoRepository plantillas;
  final ConfiguracionRepository configuracion;
  final TarjetaCreditoRepository tarjetas;
  final DeudaRepository deudas;

  Future<void> cerrar() => _baseDatos.cerrar();
}
