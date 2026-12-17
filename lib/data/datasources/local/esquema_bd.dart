/// Esquema SQLite de la app (nombres de tablas/columnas y DDL).
///
/// Convenciones:
/// * Montos en **centavos enteros** (`INTEGER`) para evitar errores de coma
///   flotante en sumas acumuladas.
/// * Fechas en microsegundos desde epoch (hora local), sin pérdida de precisión
///   respecto a `DateTime`.
/// * Las plantillas de gasto **no tienen columna de monto**: el monto se digita
///   cada mes al registrar el gasto.
abstract final class EsquemaBD {
  static const String nombreArchivo = 'finanzas_offline.db';
  static const int version = 3;

  // ---- categorias ----
  static const String tablaCategorias = 'categorias';
  static const String catId = 'id';
  static const String catNombre = 'nombre';
  static const String catPorcentaje = 'porcentaje';

  // ---- transacciones ----
  static const String tablaTransacciones = 'transacciones';
  static const String trxId = 'id';
  static const String trxTipo = 'tipo';
  static const String trxMontoCentavos = 'monto_centavos';
  static const String trxFecha = 'fecha_us';
  static const String trxCategoriaId = 'categoria_id';
  static const String trxDescripcion = 'descripcion';
  static const String trxPlantillaId = 'plantilla_id';
  // v2: tarjetas de crédito y diferidos.
  static const String trxMetodoPago = 'metodo_pago';
  static const String trxTarjetaId = 'tarjeta_id';
  static const String trxTotalCuotas = 'total_cuotas';
  static const String trxCuotaActual = 'cuota_actual';
  static const String trxGrupoDiferidoId = 'grupo_diferido_id';
  // v3: deudas.
  static const String trxDeudaId = 'deuda_id';

  // ---- tarjetas_credito (v2) ----
  static const String tablaTarjetas = 'tarjetas_credito';
  static const String tarId = 'id';
  static const String tarNombre = 'nombre';
  static const String tarCupoCentavos = 'cupo_centavos';
  static const String tarDiaCorte = 'dia_corte';
  static const String tarDiaPago = 'dia_pago';
  static const String tarColorHex = 'color_hex';

  // ---- deudas (v3) ----
  static const String tablaDeudas = 'deudas';
  static const String deuId = 'id';
  static const String deuNombre = 'nombre';
  static const String deuAcreedor = 'acreedor';
  static const String deuDiaPago = 'dia_pago';
  static const String deuCuotaCentavos = 'cuota_centavos';
  static const String deuFechaLimite = 'fecha_limite_us';

  // ---- plantillas_gasto ----
  static const String tablaPlantillas = 'plantillas_gasto';
  static const String plaId = 'id';
  static const String plaNombre = 'nombre';
  static const String plaCategoriaId = 'categoria_id';
  static const String plaNota = 'nota';
  static const String plaDiaRecordatorio = 'dia_recordatorio';

  // ---- configuracion (registro único id = 1) ----
  static const String tablaConfiguracion = 'configuracion';
  static const String cfgId = 'id';
  static const String cfgModoCalculo = 'modo_calculo';
  static const String cfgIngresoProyectadoCentavos =
      'ingreso_proyectado_centavos';
  static const int cfgIdUnico = 1;

  /// Sentencias de creación del esquema v1 (en orden de dependencias).
  static const List<String> crearV1 = [
    '''
    CREATE TABLE $tablaCategorias (
      $catId INTEGER PRIMARY KEY AUTOINCREMENT,
      $catNombre TEXT NOT NULL CHECK (length(trim($catNombre)) > 0),
      $catPorcentaje REAL NOT NULL
        CHECK ($catPorcentaje >= 0 AND $catPorcentaje <= 100)
    )
    ''',
    '''
    CREATE TABLE $tablaPlantillas (
      $plaId INTEGER PRIMARY KEY AUTOINCREMENT,
      $plaNombre TEXT NOT NULL CHECK (length(trim($plaNombre)) > 0),
      $plaCategoriaId INTEGER
        REFERENCES $tablaCategorias($catId) ON DELETE SET NULL,
      $plaNota TEXT NOT NULL DEFAULT '',
      $plaDiaRecordatorio INTEGER
        CHECK ($plaDiaRecordatorio IS NULL
               OR ($plaDiaRecordatorio BETWEEN 1 AND 31))
    )
    ''',
    '''
    CREATE TABLE $tablaTransacciones (
      $trxId INTEGER PRIMARY KEY AUTOINCREMENT,
      $trxTipo TEXT NOT NULL CHECK ($trxTipo IN ('ingreso', 'gasto')),
      $trxMontoCentavos INTEGER NOT NULL CHECK ($trxMontoCentavos > 0),
      $trxFecha INTEGER NOT NULL,
      $trxCategoriaId INTEGER
        REFERENCES $tablaCategorias($catId) ON DELETE SET NULL,
      $trxDescripcion TEXT NOT NULL DEFAULT '',
      $trxPlantillaId INTEGER
        REFERENCES $tablaPlantillas($plaId) ON DELETE SET NULL,
      CHECK ($trxTipo = 'gasto' OR $trxCategoriaId IS NULL)
    )
    ''',
    'CREATE INDEX idx_trx_fecha ON $tablaTransacciones($trxFecha DESC)',
    'CREATE INDEX idx_trx_categoria ON $tablaTransacciones($trxCategoriaId)',
    'CREATE INDEX idx_trx_plantilla ON $tablaTransacciones($trxPlantillaId)',
    'CREATE INDEX idx_pla_categoria ON $tablaPlantillas($plaCategoriaId)',
    '''
    CREATE TABLE $tablaConfiguracion (
      $cfgId INTEGER PRIMARY KEY CHECK ($cfgId = $cfgIdUnico),
      $cfgModoCalculo TEXT NOT NULL
        CHECK ($cfgModoCalculo IN ('dinamico', 'proyeccion')),
      $cfgIngresoProyectadoCentavos INTEGER NOT NULL DEFAULT 0
        CHECK ($cfgIngresoProyectadoCentavos >= 0)
    )
    ''',
    '''
    INSERT INTO $tablaConfiguracion
      ($cfgId, $cfgModoCalculo, $cfgIngresoProyectadoCentavos)
    VALUES ($cfgIdUnico, 'dinamico', 0)
    ''',
  ];

  /// Migraciones incrementales: `versionDestino → sentencias`. Cada una se
  /// ejecuta dentro de la transacción de apertura: si algo falla, la base
  /// queda intacta en su versión anterior.
  static const Map<int, List<String>> migraciones = {
    2: _migracionV2,
    3: _migracionV3,
  };

  /// v2: tarjetas de crédito, pagos de tarjeta y compras diferidas.
  ///
  /// SQLite no permite cambiar el CHECK de `tipo`, así que `transacciones` se
  /// reconstruye: tabla nueva, copia de todas las filas (como pagos en
  /// efectivo y de una cuota), cambio de nombre e índices. Ninguna tabla
  /// apunta a `transacciones`, así que borrarla no afecta a otras.
  static const List<String> _migracionV2 = [
    '''
    CREATE TABLE $tablaTarjetas (
      $tarId INTEGER PRIMARY KEY AUTOINCREMENT,
      $tarNombre TEXT NOT NULL CHECK (length(trim($tarNombre)) > 0),
      $tarCupoCentavos INTEGER
        CHECK ($tarCupoCentavos IS NULL OR $tarCupoCentavos > 0),
      $tarDiaCorte INTEGER NOT NULL CHECK ($tarDiaCorte BETWEEN 1 AND 31),
      $tarDiaPago INTEGER NOT NULL CHECK ($tarDiaPago BETWEEN 1 AND 31),
      $tarColorHex TEXT NOT NULL DEFAULT '#4F46E5'
    )
    ''',
    '''
    CREATE TABLE transacciones_v2 (
      $trxId INTEGER PRIMARY KEY AUTOINCREMENT,
      $trxTipo TEXT NOT NULL
        CHECK ($trxTipo IN ('ingreso', 'gasto', 'pagoTarjeta')),
      $trxMontoCentavos INTEGER NOT NULL CHECK ($trxMontoCentavos > 0),
      $trxFecha INTEGER NOT NULL,
      $trxCategoriaId INTEGER
        REFERENCES $tablaCategorias($catId) ON DELETE SET NULL,
      $trxDescripcion TEXT NOT NULL DEFAULT '',
      $trxPlantillaId INTEGER
        REFERENCES $tablaPlantillas($plaId) ON DELETE SET NULL,
      $trxMetodoPago TEXT NOT NULL DEFAULT 'efectivo'
        CHECK ($trxMetodoPago IN ('efectivo', 'tarjetaCredito')),
      $trxTarjetaId INTEGER
        REFERENCES $tablaTarjetas($tarId) ON DELETE RESTRICT,
      $trxTotalCuotas INTEGER NOT NULL DEFAULT 1,
      $trxCuotaActual INTEGER NOT NULL DEFAULT 1,
      $trxGrupoDiferidoId TEXT,
      CHECK ($trxTipo = 'gasto' OR $trxCategoriaId IS NULL),
      CHECK ($trxMetodoPago = 'efectivo' OR $trxTipo = 'gasto'),
      CHECK (($trxTipo = 'pagoTarjeta' OR $trxMetodoPago = 'tarjetaCredito')
             = ($trxTarjetaId IS NOT NULL)),
      CHECK ($trxTotalCuotas BETWEEN 1 AND 60),
      CHECK ($trxCuotaActual BETWEEN 1 AND $trxTotalCuotas),
      CHECK ($trxTotalCuotas = 1 OR $trxMetodoPago = 'tarjetaCredito'),
      CHECK (($trxTotalCuotas > 1) = ($trxGrupoDiferidoId IS NOT NULL))
    )
    ''',
    '''
    INSERT INTO transacciones_v2 (
      $trxId, $trxTipo, $trxMontoCentavos, $trxFecha, $trxCategoriaId,
      $trxDescripcion, $trxPlantillaId, $trxMetodoPago, $trxTarjetaId,
      $trxTotalCuotas, $trxCuotaActual, $trxGrupoDiferidoId
    )
    SELECT $trxId, $trxTipo, $trxMontoCentavos, $trxFecha, $trxCategoriaId,
      $trxDescripcion, $trxPlantillaId, 'efectivo', NULL, 1, 1, NULL
    FROM $tablaTransacciones
    ''',
    // Conserva el contador de AUTOINCREMENT: un id borrado no se reutiliza.
    '''
    INSERT INTO sqlite_sequence (name, seq)
    SELECT 'transacciones_v2', 0
    WHERE NOT EXISTS
      (SELECT 1 FROM sqlite_sequence WHERE name = 'transacciones_v2')
    ''',
    '''
    UPDATE sqlite_sequence
    SET seq = max(seq, coalesce((SELECT seq FROM sqlite_sequence
                                 WHERE name = '$tablaTransacciones'), 0))
    WHERE name = 'transacciones_v2'
    ''',
    'DROP TABLE $tablaTransacciones',
    'ALTER TABLE transacciones_v2 RENAME TO $tablaTransacciones',
    'CREATE INDEX idx_trx_fecha ON $tablaTransacciones($trxFecha DESC)',
    'CREATE INDEX idx_trx_categoria ON $tablaTransacciones($trxCategoriaId)',
    'CREATE INDEX idx_trx_plantilla ON $tablaTransacciones($trxPlantillaId)',
    'CREATE INDEX idx_trx_tarjeta ON $tablaTransacciones($trxTarjetaId)',
    'CREATE INDEX idx_trx_grupo ON $tablaTransacciones($trxGrupoDiferidoId)',
  ];

  /// v3: deudas con bancos o personas (préstamos, aumentos y abonos).
  ///
  /// Igual que en v2, `transacciones` se reconstruye para ampliar el CHECK de
  /// `tipo` y agregar `deuda_id`; todas las filas se copian sin cambios.
  static const List<String> _migracionV3 = [
    '''
    CREATE TABLE $tablaDeudas (
      $deuId INTEGER PRIMARY KEY AUTOINCREMENT,
      $deuNombre TEXT NOT NULL CHECK (length(trim($deuNombre)) > 0),
      $deuAcreedor TEXT NOT NULL DEFAULT 'persona'
        CHECK ($deuAcreedor IN ('banco', 'persona')),
      $deuDiaPago INTEGER
        CHECK ($deuDiaPago IS NULL OR ($deuDiaPago BETWEEN 1 AND 31)),
      $deuCuotaCentavos INTEGER
        CHECK ($deuCuotaCentavos IS NULL OR $deuCuotaCentavos > 0),
      $deuFechaLimite INTEGER
    )
    ''',
    '''
    CREATE TABLE transacciones_v3 (
      $trxId INTEGER PRIMARY KEY AUTOINCREMENT,
      $trxTipo TEXT NOT NULL
        CHECK ($trxTipo IN ('ingreso', 'gasto', 'pagoTarjeta',
                            'prestamoRecibido', 'cargoDeuda', 'abonoDeuda')),
      $trxMontoCentavos INTEGER NOT NULL CHECK ($trxMontoCentavos > 0),
      $trxFecha INTEGER NOT NULL,
      $trxCategoriaId INTEGER
        REFERENCES $tablaCategorias($catId) ON DELETE SET NULL,
      $trxDescripcion TEXT NOT NULL DEFAULT '',
      $trxPlantillaId INTEGER
        REFERENCES $tablaPlantillas($plaId) ON DELETE SET NULL,
      $trxMetodoPago TEXT NOT NULL DEFAULT 'efectivo'
        CHECK ($trxMetodoPago IN ('efectivo', 'tarjetaCredito')),
      $trxTarjetaId INTEGER
        REFERENCES $tablaTarjetas($tarId) ON DELETE RESTRICT,
      $trxTotalCuotas INTEGER NOT NULL DEFAULT 1,
      $trxCuotaActual INTEGER NOT NULL DEFAULT 1,
      $trxGrupoDiferidoId TEXT,
      $trxDeudaId INTEGER
        REFERENCES $tablaDeudas($deuId) ON DELETE RESTRICT,
      CHECK ($trxTipo = 'gasto' OR $trxCategoriaId IS NULL),
      CHECK ($trxMetodoPago = 'efectivo' OR $trxTipo = 'gasto'),
      CHECK (($trxTipo = 'pagoTarjeta' OR $trxMetodoPago = 'tarjetaCredito')
             = ($trxTarjetaId IS NOT NULL)),
      CHECK ($trxTotalCuotas BETWEEN 1 AND 60),
      CHECK ($trxCuotaActual BETWEEN 1 AND $trxTotalCuotas),
      CHECK ($trxTotalCuotas = 1 OR $trxMetodoPago = 'tarjetaCredito'),
      CHECK (($trxTotalCuotas > 1) = ($trxGrupoDiferidoId IS NOT NULL)),
      CHECK (($trxTipo IN ('prestamoRecibido', 'cargoDeuda', 'abonoDeuda'))
             = ($trxDeudaId IS NOT NULL))
    )
    ''',
    '''
    INSERT INTO transacciones_v3 (
      $trxId, $trxTipo, $trxMontoCentavos, $trxFecha, $trxCategoriaId,
      $trxDescripcion, $trxPlantillaId, $trxMetodoPago, $trxTarjetaId,
      $trxTotalCuotas, $trxCuotaActual, $trxGrupoDiferidoId, $trxDeudaId
    )
    SELECT $trxId, $trxTipo, $trxMontoCentavos, $trxFecha, $trxCategoriaId,
      $trxDescripcion, $trxPlantillaId, $trxMetodoPago, $trxTarjetaId,
      $trxTotalCuotas, $trxCuotaActual, $trxGrupoDiferidoId, NULL
    FROM $tablaTransacciones
    ''',
    // Conserva el contador de AUTOINCREMENT: un id borrado no se reutiliza.
    '''
    INSERT INTO sqlite_sequence (name, seq)
    SELECT 'transacciones_v3', 0
    WHERE NOT EXISTS
      (SELECT 1 FROM sqlite_sequence WHERE name = 'transacciones_v3')
    ''',
    '''
    UPDATE sqlite_sequence
    SET seq = max(seq, coalesce((SELECT seq FROM sqlite_sequence
                                 WHERE name = '$tablaTransacciones'), 0))
    WHERE name = 'transacciones_v3'
    ''',
    'DROP TABLE $tablaTransacciones',
    'ALTER TABLE transacciones_v3 RENAME TO $tablaTransacciones',
    'CREATE INDEX idx_trx_fecha ON $tablaTransacciones($trxFecha DESC)',
    'CREATE INDEX idx_trx_categoria ON $tablaTransacciones($trxCategoriaId)',
    'CREATE INDEX idx_trx_plantilla ON $tablaTransacciones($trxPlantillaId)',
    'CREATE INDEX idx_trx_tarjeta ON $tablaTransacciones($trxTarjetaId)',
    'CREATE INDEX idx_trx_grupo ON $tablaTransacciones($trxGrupoDiferidoId)',
    'CREATE INDEX idx_trx_deuda ON $tablaTransacciones($trxDeudaId)',
  ];
}
