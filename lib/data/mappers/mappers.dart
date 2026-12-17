import '../../domain/domain.dart';
import '../datasources/local/esquema_bd.dart';

/// Conversión entre entidades de dominio y filas SQLite.
///
/// El `id` nunca se escribe en la fila: lo asigna SQLite (AUTOINCREMENT) al
/// insertar y se usa en el `WHERE` al actualizar.
abstract final class CategoriaMapper {
  static Map<String, Object?> aFila(Categoria c) => {
    EsquemaBD.catNombre: c.nombre,
    EsquemaBD.catPorcentaje: c.porcentaje,
  };

  static Categoria desdeFila(Map<String, Object?> fila) => Categoria(
    id: fila[EsquemaBD.catId] as int,
    nombre: fila[EsquemaBD.catNombre] as String,
    porcentaje: (fila[EsquemaBD.catPorcentaje] as num).toDouble(),
  );
}

abstract final class TransaccionMapper {
  static Map<String, Object?> aFila(Transaccion t) => {
    EsquemaBD.trxTipo: t.tipo.name,
    EsquemaBD.trxMontoCentavos: dolaresACentavos(t.monto),
    EsquemaBD.trxFecha: t.fecha.microsecondsSinceEpoch,
    EsquemaBD.trxCategoriaId: t.categoriaId,
    EsquemaBD.trxDescripcion: t.descripcion,
    EsquemaBD.trxPlantillaId: t.plantillaId,
    EsquemaBD.trxMetodoPago: t.metodoPago.name,
    EsquemaBD.trxTarjetaId: t.tarjetaId,
    EsquemaBD.trxTotalCuotas: t.totalCuotas,
    EsquemaBD.trxCuotaActual: t.cuotaActual,
    EsquemaBD.trxGrupoDiferidoId: t.grupoDiferidoId,
    EsquemaBD.trxDeudaId: t.deudaId,
  };

  static Transaccion desdeFila(Map<String, Object?> fila) => Transaccion(
    id: fila[EsquemaBD.trxId] as int,
    tipo: TipoTransaccion.values.byName(fila[EsquemaBD.trxTipo] as String),
    monto: centavosADolares(fila[EsquemaBD.trxMontoCentavos] as int),
    fecha: DateTime.fromMicrosecondsSinceEpoch(fila[EsquemaBD.trxFecha] as int),
    categoriaId: fila[EsquemaBD.trxCategoriaId] as int?,
    descripcion: fila[EsquemaBD.trxDescripcion] as String? ?? '',
    plantillaId: fila[EsquemaBD.trxPlantillaId] as int?,
    metodoPago: MetodoPago.values.byName(
      fila[EsquemaBD.trxMetodoPago] as String? ?? MetodoPago.efectivo.name,
    ),
    tarjetaId: fila[EsquemaBD.trxTarjetaId] as int?,
    totalCuotas: fila[EsquemaBD.trxTotalCuotas] as int? ?? 1,
    cuotaActual: fila[EsquemaBD.trxCuotaActual] as int? ?? 1,
    grupoDiferidoId: fila[EsquemaBD.trxGrupoDiferidoId] as String?,
    deudaId: fila[EsquemaBD.trxDeudaId] as int?,
  );

  /// Fila de `TransaccionLocalDataSource.totales`.
  static TotalMovimientos totalDesdeFila(Map<String, Object?> fila) =>
      TotalMovimientos(
        tipo: TipoTransaccion.values.byName(fila[EsquemaBD.trxTipo] as String),
        metodoPago: MetodoPago.values.byName(
          fila[EsquemaBD.trxMetodoPago] as String,
        ),
        tarjetaId: fila[EsquemaBD.trxTarjetaId] as int?,
        deudaId: fila[EsquemaBD.trxDeudaId] as int?,
        monto: centavosADolares((fila['total'] as num).toInt()),
      );
}

abstract final class DeudaMapper {
  static Map<String, Object?> aFila(Deuda d) => {
    EsquemaBD.deuNombre: d.nombre,
    EsquemaBD.deuAcreedor: d.acreedor.name,
    EsquemaBD.deuDiaPago: d.diaPago,
    EsquemaBD.deuCuotaCentavos: d.cuotaMensual == null
        ? null
        : dolaresACentavos(d.cuotaMensual!),
    EsquemaBD.deuFechaLimite: d.fechaLimite?.microsecondsSinceEpoch,
  };

  static Deuda desdeFila(Map<String, Object?> fila) {
    final cuota = fila[EsquemaBD.deuCuotaCentavos] as int?;
    final limite = fila[EsquemaBD.deuFechaLimite] as int?;
    return Deuda(
      id: fila[EsquemaBD.deuId] as int,
      nombre: fila[EsquemaBD.deuNombre] as String,
      acreedor: TipoAcreedor.values.byName(
        fila[EsquemaBD.deuAcreedor] as String,
      ),
      diaPago: fila[EsquemaBD.deuDiaPago] as int?,
      cuotaMensual: cuota == null ? null : centavosADolares(cuota),
      fechaLimite: limite == null
          ? null
          : DateTime.fromMicrosecondsSinceEpoch(limite),
    );
  }
}

abstract final class TarjetaCreditoMapper {
  static Map<String, Object?> aFila(TarjetaCredito t) => {
    EsquemaBD.tarNombre: t.nombre,
    EsquemaBD.tarCupoCentavos: t.cupoTotal == null
        ? null
        : dolaresACentavos(t.cupoTotal!),
    EsquemaBD.tarDiaCorte: t.diaCorte,
    EsquemaBD.tarDiaPago: t.diaPago,
    EsquemaBD.tarColorHex: t.colorHex,
  };

  static TarjetaCredito desdeFila(Map<String, Object?> fila) {
    final cupo = fila[EsquemaBD.tarCupoCentavos] as int?;
    return TarjetaCredito(
      id: fila[EsquemaBD.tarId] as int,
      nombre: fila[EsquemaBD.tarNombre] as String,
      cupoTotal: cupo == null ? null : centavosADolares(cupo),
      diaCorte: fila[EsquemaBD.tarDiaCorte] as int,
      diaPago: fila[EsquemaBD.tarDiaPago] as int,
      colorHex: fila[EsquemaBD.tarColorHex] as String,
    );
  }
}

abstract final class PlantillaGastoMapper {
  static Map<String, Object?> aFila(PlantillaGasto p) => {
    EsquemaBD.plaNombre: p.nombre,
    EsquemaBD.plaCategoriaId: p.categoriaId,
    EsquemaBD.plaNota: p.nota,
    EsquemaBD.plaDiaRecordatorio: p.diaRecordatorio,
  };

  static PlantillaGasto desdeFila(Map<String, Object?> fila) => PlantillaGasto(
    id: fila[EsquemaBD.plaId] as int,
    nombre: fila[EsquemaBD.plaNombre] as String,
    categoriaId: fila[EsquemaBD.plaCategoriaId] as int?,
    nota: fila[EsquemaBD.plaNota] as String? ?? '',
    diaRecordatorio: fila[EsquemaBD.plaDiaRecordatorio] as int?,
  );
}

abstract final class ConfiguracionMapper {
  static Map<String, Object?> aFila(ConfiguracionPresupuesto c) => {
    EsquemaBD.cfgModoCalculo: c.modoCalculo.name,
    EsquemaBD.cfgIngresoProyectadoCentavos: dolaresACentavos(
      c.ingresoProyectado,
    ),
  };

  static ConfiguracionPresupuesto desdeFila(Map<String, Object?> fila) =>
      ConfiguracionPresupuesto(
        modoCalculo: ModoCalculo.values.byName(
          fila[EsquemaBD.cfgModoCalculo] as String,
        ),
        ingresoProyectado: centavosADolares(
          fila[EsquemaBD.cfgIngresoProyectadoCentavos] as int,
        ),
      );
}
