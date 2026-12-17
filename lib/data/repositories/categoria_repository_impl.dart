import '../../domain/domain.dart';
import '../datasources/local/categoria_local_datasource.dart';
import '../datasources/local/esquema_bd.dart';
import '../datasources/local/notificador_cambios.dart';
import '../mappers/mappers.dart';

/// Repositorio SQLite de categorías con streams reactivos.
class CategoriaRepositoryImpl implements CategoriaRepository {
  CategoriaRepositoryImpl(this._fuente, this._notificador);

  final CategoriaLocalDataSource _fuente;
  final NotificadorCambios _notificador;

  static const _tablas = {EsquemaBD.tablaCategorias};

  /// Eliminar una categoría deja en NULL la referencia en transacciones y
  /// plantillas (ON DELETE SET NULL), así que también cambian esas tablas.
  static const _tablasAfectadasAlEliminar = {
    EsquemaBD.tablaCategorias,
    EsquemaBD.tablaTransacciones,
    EsquemaBD.tablaPlantillas,
  };

  @override
  Stream<List<Categoria>> observarTodas() =>
      _notificador.observar(tablas: _tablas, consulta: obtenerTodas);

  @override
  Future<List<Categoria>> obtenerTodas() async =>
      (await _fuente.obtenerTodas()).map(CategoriaMapper.desdeFila).toList();

  @override
  Future<Categoria?> obtenerPorId(int id) async {
    final fila = await _fuente.obtenerPorId(id);
    return fila == null ? null : CategoriaMapper.desdeFila(fila);
  }

  @override
  Future<Categoria> guardar(Categoria categoria) async {
    final fila = CategoriaMapper.aFila(categoria);
    final id = categoria.id;
    final Categoria guardada;
    if (id == null) {
      guardada = categoria.copyWith(id: await _fuente.insertar(fila));
    } else {
      if (await _fuente.actualizar(id, fila) == 0) {
        throw EntidadNoEncontradaException('Categoria', id);
      }
      guardada = categoria;
    }
    _notificador.notificar(_tablas);
    return guardada;
  }

  @override
  Future<void> eliminar(int id) async {
    if (await _fuente.eliminar(id) > 0) {
      _notificador.notificar(_tablasAfectadasAlEliminar);
    }
  }
}
