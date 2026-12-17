import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/domain.dart';
import '../../registro.dart';

/// Estado de los filtros del historial y de la lista reactiva resultante.
class HistorialController extends ChangeNotifier {
  HistorialController(this._repo, {this._reloj = DateTime.now}) {
    _suscribir();
  }

  /// Opciones de rango en días; `null` = todo el historial.
  static const rangos = <int?>[7, 15, 30, 90, null];

  final TransaccionRepository _repo;
  final DateTime Function() _reloj;
  StreamSubscription<List<Transaccion>>? _suscripcion;

  TipoTransaccion? _tipo;
  int? _dias = FiltroTransacciones.diasPorDefecto;
  int? _categoriaId;
  FiltroMetodoPago? _metodo;
  List<Transaccion>? _movimientos;

  TipoTransaccion? get tipo => _tipo;
  int? get dias => _dias;
  int? get categoriaId => _categoriaId;

  /// `null` = cualquier forma de pago.
  FiltroMetodoPago? get metodo => _metodo;

  /// `null` solo hasta la primera lectura.
  List<Transaccion>? get movimientos => _movimientos;

  bool get hayFiltrosActivos =>
      _tipo != null ||
      _dias != FiltroTransacciones.diasPorDefecto ||
      _categoriaId != null ||
      _metodo != null;

  FiltroTransacciones get filtro {
    final dias = _dias;
    return dias == null
        ? FiltroTransacciones(
            tipo: _tipo,
            categoriaId: _categoriaId,
            metodo: _metodo,
            hasta: inicioDelDiaSiguiente(_reloj()),
          )
        : FiltroTransacciones.ultimosDias(
            dias,
            ahora: _reloj(),
            tipo: _tipo,
            categoriaId: _categoriaId,
            metodo: _metodo,
          );
  }

  // Las combinaciones imposibles se corrigen solas: los ingresos, los pagos
  // de tarjeta y los movimientos de deuda no tienen categoría, y un ingreso
  // nunca es con tarjeta ni de una deuda.
  //
  // Los tipos "solo gastos" y "solo ingresos" no incluyen movimientos de
  // deuda: un préstamo no es ingreso y un abono no es gasto.
  void cambiarTipo(TipoTransaccion? tipo) {
    _tipo = tipo;
    if (tipo != null && tipo != TipoTransaccion.gasto) _categoriaId = null;
    if (tipo == TipoTransaccion.gasto &&
        (_metodo == FiltroMetodoPago.pagosTarjeta ||
            _metodo == FiltroMetodoPago.deudas)) {
      _metodo = null;
    }
    if (tipo == TipoTransaccion.ingreso &&
        _metodo != FiltroMetodoPago.efectivo) {
      _metodo = null;
    }
    if (tipo != null &&
        tipo != TipoTransaccion.gasto &&
        tipo != TipoTransaccion.ingreso) {
      _metodo = null;
    }
    _aplicar();
  }

  void cambiarMetodo(FiltroMetodoPago? metodo) {
    _metodo = metodo;
    switch (metodo) {
      case FiltroMetodoPago.tarjetaCredito:
        if (_tipo != TipoTransaccion.gasto) _tipo = null;
      case FiltroMetodoPago.pagosTarjeta || FiltroMetodoPago.deudas:
        _tipo = null;
        _categoriaId = null;
      case FiltroMetodoPago.efectivo:
        if (_tipo != TipoTransaccion.gasto &&
            _tipo != TipoTransaccion.ingreso) {
          _tipo = null;
        }
      case null:
        break;
    }
    _aplicar();
  }

  void cambiarDias(int? dias) {
    _dias = dias;
    _aplicar();
  }

  void cambiarCategoria(int? id) {
    _categoriaId = id;
    if (id != null && _tipo != TipoTransaccion.gasto) _tipo = null;
    if (id != null &&
        (_metodo == FiltroMetodoPago.pagosTarjeta ||
            _metodo == FiltroMetodoPago.deudas)) {
      _metodo = null;
    }
    _aplicar();
  }

  void limpiar() {
    _tipo = null;
    _dias = FiltroTransacciones.diasPorDefecto;
    _categoriaId = null;
    _metodo = null;
    _aplicar();
  }

  /// Recalcula la ventana de días (p. ej. al volver a la app otro día).
  void refrescar() => _suscribir();

  void _aplicar() {
    _suscribir();
    notifyListeners();
  }

  void _suscribir() {
    _suscripcion?.cancel();
    _suscripcion = _repo.observar(filtro).listen((lista) {
      _movimientos = lista;
      notifyListeners();
    }, onError: (Object e) => registrarError('Error en historial', e));
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    super.dispose();
  }
}
