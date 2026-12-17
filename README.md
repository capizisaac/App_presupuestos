# Finanzas Offline

Aplicación móvil de finanzas personales y familiares hecha en **Flutter**. Funciona **100 % sin internet**: todos los datos se guardan en el teléfono (SQLite) y nada sale del dispositivo.

## Funciones

- **Inicio:** balance neto del periodo, barra de gasto total y barras de progreso por categoría, con los últimos movimientos editables en un toque.
- **Registro rápido** de ingresos y gastos con fecha y hora editables, destello verde de confirmación y regreso automático al Inicio.
- **Plantillas de gasto** para servicios variables (agua, luz, internet): nombre y categoría ya definidos; solo se escribe el monto del mes.
- **Categorías por porcentaje:** cada categoría guarda un % y su tope en dólares se calcula solo, en dos modos:
  - *Dinámico:* tope = ingreso real × %.
  - *Proyección fija:* tope = ingreso proyectado del mes × %.
  - Con ingreso en $0.00, las barras usan la proyección base y nunca quedan vacías ni bloqueadas.
- **Alertas:** la barra se pone ámbar al 80 % del tope; al pasar del 100 % se pone roja y aparecen un aviso dentro de la app y una notificación del sistema.
- **Historial** con filtros en tiempo real por tipo, rango de fechas (últimos 7 días por defecto) y categoría.
- **Tarjetas de crédito** con compras diferidas en cuotas.

## Arquitectura

Arquitectura por capas (Clean Architecture):

| Carpeta | Contenido |
|---|---|
| `lib/domain/` | Entidades, reglas de cálculo, alertas y contratos de repositorios |
| `lib/data/` | Base de datos SQLite (`sqflite`), fuentes de datos locales y repositorios concretos |
| `lib/presentation/` | Pantallas, widgets y controladores (`Provider` + `ChangeNotifier`) |

Cada cambio en los datos actualiza el Inicio y el Historial sin recargas manuales (patrón Observador).

## Ejecutar

```bash
flutter pub get
flutter test
flutter run
```

## Mejoras a futuro

- **Crear categorías desde el listado al registrar un movimiento.** Hoy, crear una categoría solo es posible desde la pantalla de Categorías, lo que resulta poco cómodo e intuitivo. Antes se podía crear directamente desde el listado de categorías. La idea es recuperar esa opción (por ejemplo, un “+ Nueva categoría” dentro del selector del formulario) para crearla sin salir del registro y dejarla ya seleccionada.
- **Registro de deudas.** Poder anotar dinero que se le debe a un banco (por ejemplo, un préstamo) o a una persona, distinto de una tarjeta de crédito: a quién se le debe, monto total, abonos realizados y saldo pendiente, para ver cuánto falta por pagar.
