/// Capa de dominio: entidades, reglas de negocio y contratos de repositorio.
/// Dart puro, sin dependencias de Flutter ni de la base de datos.
library;

export 'entities/categoria.dart';
export 'entities/configuracion_presupuesto.dart';
export 'entities/deuda.dart';
export 'entities/plantilla_gasto.dart';
export 'entities/tarjeta_credito.dart';
export 'entities/transaccion.dart';
export 'exceptions/entidad_no_encontrada_exception.dart';
export 'exceptions/validacion_exception.dart';
export 'repositories/categoria_repository.dart';
export 'repositories/configuracion_repository.dart';
export 'repositories/deuda_repository.dart';
export 'repositories/plantilla_gasto_repository.dart';
export 'repositories/tarjeta_credito_repository.dart';
export 'repositories/transaccion_repository.dart';
export 'services/avisos_deuda.dart';
export 'services/calculadora_presupuesto.dart';
export 'services/calculadora_saldos.dart';
export 'services/detector_alertas.dart';
export 'services/plan_diferido.dart';
export 'services/resumen_presupuesto.dart';
export 'services/servicio_notificaciones.dart';
export 'utils/fechas.dart';
export 'utils/formato_moneda.dart';
export 'utils/montos.dart';
export 'value_objects/estado_alerta.dart';
export 'value_objects/filtro_transacciones.dart';
export 'value_objects/movimiento_contable.dart';
export 'value_objects/periodo_presupuesto.dart';
