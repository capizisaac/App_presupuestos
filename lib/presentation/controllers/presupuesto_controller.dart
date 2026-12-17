import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/domain.dart';
import '../../registro.dart';

/// Observador central: escucha los repositorios y mantiene el resumen del mes,
/// los saldos (efectivo, deuda de tarjetas, deudas y balance neto real), los
/// últimos movimientos, categorías, plantillas, tarjetas, deudas, alertas de
/// exceso y recordatorios de pago.
class PresupuestoController extends ChangeNotifier {
  PresupuestoController({
    required CategoriaRepository categorias,
    required TransaccionRepository transacciones,
    required PlantillaGastoRepository plantillas,
    required ConfiguracionRepository configuracion,
    required TarjetaCreditoRepository tarjetas,
    required DeudaRepository deudas,
    required this._notificaciones,
    this._reloj = DateTime.now,
  }) : _categoriasRepo = categorias,
       _transaccionesRepo = transacciones,
       _plantillasRepo = plantillas,
       _configuracionRepo = configuracion,
       _tarjetasRepo = tarjetas,
       _deudasRepo = deudas,
       _periodo = PeriodoPresupuesto.mesDe(_reloj()),
       _dia = inicioDelDia(_reloj());

  static const cantidadRecientes = 5;

  final CategoriaRepository _categoriasRepo;
  final TransaccionRepository _transaccionesRepo;
  final PlantillaGastoRepository _plantillasRepo;
  final ConfiguracionRepository _configuracionRepo;
  final TarjetaCreditoRepository _tarjetasRepo;
  final DeudaRepository _deudasRepo;
  final ServicioNotificaciones _notificaciones;
  final DateTime Function() _reloj;

  final _detector = DetectorAlertas();
  final _suscripciones = <StreamSubscription<Object?>>[];
  StreamSubscription<List<Transaccion>>? _delMes;
  StreamSubscription<List<Transaccion>>? _deRecientes;
  final _listo = Completer<void>();

  PeriodoPresupuesto _periodo;
  DateTime _dia;
  List<Categoria>? _categorias;
  List<Transaccion>? _transaccionesMes;
  List<Transaccion>? _recientes;
  List<PlantillaGasto>? _plantillas;
  ConfiguracionPresupuesto? _configuracion;
  ResumenPresupuesto? _resumen;
  List<TarjetaCredito>? _tarjetas;
  List<Deuda>? _deudasLeidas;
  List<Deuda> _deudas = const [];
  List<TotalMovimientos>? _totales;
  SaldosActuales _saldos = SaldosActuales.vacio;
  List<AvisoPago> _avisosPago = const [];
  List<AvisoDeuda> _avisosDeuda = const [];

  /// Recordatorio programado por id de notificación, para no reprogramar sin
  /// cambios.
  final _recordatorios = <int, _Recordatorio>{};
  bool _recordatoriosRevisados = false;
  List<AlertaExceso> _alertas = const [];
  Object? _error;

  PeriodoPresupuesto get periodo => _periodo;
  List<Categoria> get categorias => _categorias ?? const [];
  List<Transaccion> get recientes => _recientes ?? const [];
  List<PlantillaGasto> get plantillas => _plantillas ?? const [];
  ConfiguracionPresupuesto get configuracion =>
      _configuracion ?? ConfiguracionPresupuesto.porDefecto();
  ResumenPresupuesto? get resumen => _resumen;
  List<TarjetaCredito> get tarjetas => _tarjetas ?? const [];

  /// Deudas ordenadas: primero las pendientes, luego las ya pagadas.
  List<Deuda> get deudas => _deudas;

  /// Efectivo disponible, deuda por tarjeta y balance neto real (acumulados).
  SaldosActuales get saldos => _saldos;

  /// Tarjetas con deuda cuyo pago vence en 3 días o menos.
  List<AvisoPago> get avisosPago => _avisosPago;

  /// Deudas con saldo cuyo pago o fecha máxima se acerca (o ya pasó).
  List<AvisoDeuda> get avisosDeuda => _avisosDeuda;

  Deuda? deuda(int? id) {
    for (final d in deudas) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Nombre de la deuda, o "Deuda eliminada".
  String nombreDeuda(int? id) => deuda(id)?.nombre ?? 'Deuda eliminada';

  TarjetaCredito? tarjeta(int? id) {
    for (final t in tarjetas) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Nombre de la tarjeta, o "Tarjeta eliminada".
  String nombreTarjeta(int? id) => tarjeta(id)?.nombre ?? 'Tarjeta eliminada';

  /// Excesos recién detectados, pendientes de mostrar como banner.
  List<AlertaExceso> get alertas => _alertas;

  /// Último error al leer la base local, si lo hubo.
  Object? get error => _error;

  /// Nombre de la categoría, o "Sin categoría".
  String nombreCategoria(int? id) {
    for (final c in categorias) {
      if (c.id == id) return c.nombre;
    }
    return 'Sin categoría';
  }

  /// Se completa cuando llegaron los primeros datos (sin loaders en la UI).
  Future<void> iniciar() {
    _escuchar(_categoriasRepo.observarTodas(), (v) => _categorias = v);
    _escuchar(_plantillasRepo.observarTodas(), (v) => _plantillas = v);
    _escuchar(_configuracionRepo.observar(), (v) => _configuracion = v);
    _escuchar(_tarjetasRepo.observarTodas(), (v) => _tarjetas = v);
    _escuchar(_deudasRepo.observarTodas(), (v) => _deudasLeidas = v);
    _escuchar(_transaccionesRepo.observarTotales(), (v) => _totales = v);
    _observarRecientes();
    _observarMes();
    return _listo.future;
  }

  /// Llamar al volver a primer plano: si cambió el día, actualiza los
  /// últimos movimientos (las cuotas de hoy ya cuentan); si cambió el mes,
  /// reinicia el periodo.
  void refrescar() {
    final hoy = inicioDelDia(_reloj());
    if (hoy != _dia) {
      // Al llegar los recientes del nuevo día se recalcula todo.
      _dia = hoy;
      _observarRecientes();
    }
    final actual = PeriodoPresupuesto.mesDe(_reloj());
    if (actual == _periodo) return;
    _periodo = actual;
    _transaccionesMes = null;
    final delMesAnterior = _detector.vigentes;
    _detector.reiniciar();
    _retirarResueltas(delMesAnterior);
    _alertas = const [];
    _observarMes();
  }

  /// Retira del sistema las notificaciones de excesos que ya no existen.
  void _retirarResueltas(List<AlertaExceso> anteriores) {
    final vigentes = {for (final a in _detector.vigentes) a.categoriaId};
    for (final alerta in anteriores) {
      if (!vigentes.contains(alerta.categoriaId)) {
        _notificaciones.cancelar(alerta.idNotificacion);
      }
    }
  }

  void descartarAlertas() {
    if (_alertas.isEmpty) return;
    _alertas = const [];
    notifyListeners();
  }

  /// Las cuotas futuras de un diferido no se muestran antes de su fecha.
  void _observarRecientes() {
    _deRecientes?.cancel();
    _deRecientes = _transaccionesRepo
        .observar(
          FiltroTransacciones.recientes(
            cantidadRecientes,
            hasta: inicioDelDiaSiguiente(_dia),
          ),
        )
        .listen((v) {
          _recientes = v;
          _recalcular();
        }, onError: _fallar);
  }

  void _observarMes() {
    _delMes?.cancel();
    _delMes = _transaccionesRepo
        .observar(
          FiltroTransacciones(desde: _periodo.inicio, hasta: _periodo.fin),
        )
        .listen((v) {
          _transaccionesMes = v;
          _recalcular();
        }, onError: _fallar);
  }

  void _escuchar<T>(Stream<T> stream, void Function(T) asignar) {
    _suscripciones.add(
      stream.listen((valor) {
        asignar(valor);
        _recalcular();
      }, onError: _fallar),
    );
  }

  void _fallar(Object error, StackTrace stack) {
    registrarError('Error leyendo la base local', '$error\n$stack');
    _error = error;
    if (!_listo.isCompleted) _listo.complete();
    notifyListeners();
  }

  void _recalcular() {
    final categorias = _categorias;
    final transacciones = _transaccionesMes;
    final configuracion = _configuracion;
    final tarjetas = _tarjetas;
    final deudas = _deudasLeidas;
    final totales = _totales;
    if (categorias == null ||
        transacciones == null ||
        configuracion == null ||
        tarjetas == null ||
        deudas == null ||
        totales == null ||
        _recientes == null ||
        _plantillas == null) {
      return;
    }
    // La app puede seguir abierta al cambiar el día o el mes.
    final ahora = _reloj();
    if (PeriodoPresupuesto.mesDe(ahora) != _periodo) {
      refrescar();
      return;
    }
    if (inicioDelDia(ahora) != _dia) {
      _dia = inicioDelDia(ahora);
      _observarRecientes();
    }
    _saldos = const CalculadoraSaldos().calcular(totales);
    const avisos = PlanificadorAvisosPago();
    _avisosPago = [
      for (final t in tarjetas)
        ?avisos.avisoVigente(t, _saldos.deudaDe(t.id), ahora),
    ]..sort((a, b) => a.diasRestantes.compareTo(b.diasRestantes));
    const avisosDeuda = PlanificadorAvisosDeuda();
    _avisosDeuda = [
      for (final d in deudas)
        ?avisosDeuda.avisoVigente(d, _saldos.saldoDeDeuda(d.id), ahora),
    ]..sort((a, b) => a.diasRestantes.compareTo(b.diasRestantes));
    // Las pendientes primero (con su orden alfabético); las pagadas al final.
    _deudas = [
      for (final d in deudas)
        if (_saldos.saldoDeDeuda(d.id) > 0) d,
      for (final d in deudas)
        if (_saldos.saldoDeDeuda(d.id) <= 0) d,
    ];
    _programarRecordatorios(tarjetas, _deudas, ahora);
    final resumen = const CalculadoraPresupuesto().calcular(
      categorias: categorias,
      transacciones: transacciones,
      configuracion: configuracion,
      periodo: _periodo,
    );
    _resumen = resumen;
    final anteriores = _detector.vigentes;
    final nuevas = _detector.evaluar(resumen);
    _retirarResueltas(anteriores);

    // El banner conserva lo no descartado, con cifras al día; lo que dejó de
    // estar excedido desaparece.
    final pendientes = {
      for (final a in [..._alertas, ...nuevas]) a.categoriaId,
    };
    _alertas = [
      for (final a in _detector.vigentes)
        if (pendientes.contains(a.categoriaId)) a,
    ];
    for (final alerta in nuevas) {
      _notificaciones.mostrar(
        id: alerta.idNotificacion,
        titulo: alerta.titulo,
        mensaje: alerta.mensaje,
      );
    }
    if (!_listo.isCompleted) _listo.complete();
    notifyListeners();
  }

  /// Mantiene una notificación programada por tarjeta con deuda (3 días
  /// antes de su pago) y por deuda con saldo (antes de su pago mensual o de
  /// su fecha máxima); la retira si ya no hace falta o se eliminaron.
  void _programarRecordatorios(
    List<TarjetaCredito> tarjetas,
    List<Deuda> deudas,
    DateTime ahora,
  ) {
    const avisos = PlanificadorAvisosPago();
    const avisosDeuda = PlanificadorAvisosDeuda();
    final deseados = <int, _Recordatorio>{};
    for (final t in tarjetas) {
      final cuando = avisos.proximoRecordatorio(
        t,
        _saldos.deudaDe(t.id),
        ahora,
      );
      if (cuando == null) continue;
      final pago = cuando.add(
        const Duration(days: PlanificadorAvisosPago.diasAnticipacion),
      );
      deseados[AvisoPago.idNotificacion(t.id!)] = (
        cuando: cuando,
        titulo: 'Pago de tarjeta: ${t.nombre}',
        mensaje:
            'Vence en ${PlanificadorAvisosPago.diasAnticipacion} días '
            '(día ${pago.day}). Abre Finanzas para ver cuánto debes.',
      );
    }
    for (final d in deudas) {
      final r = avisosDeuda.proximoRecordatorio(
        d,
        _saldos.saldoDeDeuda(d.id),
        ahora,
      );
      if (r == null) continue;
      final dias = diasEntre(r.cuando, r.fecha);
      final fecha = '${r.fecha.day}/${r.fecha.month}/${r.fecha.year}';
      deseados[AvisoDeuda.idNotificacion(d.id!)] = switch (r.motivo) {
        MotivoAvisoDeuda.pagoMensual => (
          cuando: r.cuando,
          titulo: 'Pago de deuda: ${d.nombre}',
          mensaje:
              'Vence en $dias días (día ${r.fecha.day}). Abre Finanzas para '
              'registrar tu abono.',
        ),
        MotivoAvisoDeuda.fechaLimite => (
          cuando: r.cuando,
          titulo: 'Fecha máxima de pago: ${d.nombre}',
          mensaje: dias > 0
              ? 'Vence en $dias días ($fecha) y aún tienes saldo pendiente.'
              : 'Hoy es la fecha máxima para terminar de pagar.',
        ),
      };
    }
    // Al abrir la app no se sabe qué quedó programado en otra sesión: se
    // retiran los de tarjetas y deudas que ya no lo necesitan.
    final aRetirar = _recordatoriosRevisados
        ? _recordatorios.keys.where((id) => !deseados.containsKey(id))
        : [
            for (final t in tarjetas) AvisoPago.idNotificacion(t.id!),
            for (final d in deudas) AvisoDeuda.idNotificacion(d.id!),
          ].where((id) => !deseados.containsKey(id));
    for (final id in aRetirar.toList()) {
      _recordatorios.remove(id);
      _notificaciones.cancelar(id);
    }
    _recordatoriosRevisados = true;
    for (final MapEntry(key: id, value: deseado) in deseados.entries) {
      if (_recordatorios[id] == deseado) continue;
      _recordatorios[id] = deseado;
      _notificaciones.programar(
        id: id,
        titulo: deseado.titulo,
        mensaje: deseado.mensaje,
        fecha: deseado.cuando,
      );
    }
  }

  @override
  void dispose() {
    for (final s in _suscripciones) {
      s.cancel();
    }
    _delMes?.cancel();
    _deRecientes?.cancel();
    super.dispose();
  }
}

typedef _Recordatorio = ({DateTime cuando, String titulo, String mensaje});
