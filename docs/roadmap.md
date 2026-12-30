# Roadmap

## Principios

- App offline-first para Android en un solo usuario: la UI lee exclusivamente desde Drift y los montos conservan moneda y tasa vigente sin recalcular el historial.
- Avanzar por fases verticales verificables con tests antes de agregar complejidad especulativa.

## Fase 0 — Base del proyecto (completada)

- Scaffold Flutter (`ahorra_app`), Riverpod, base Drift vacía (`schemaVersion = 1`) y estructura por features.

## Fase 1 — Fundación y tasas de cambio (completada)

- Login de sesión única con tokens en almacenamiento seguro y cliente `Dio` con refresco rotativo single-flight.
- Navegación principal con `go_router` (5 pestañas + subruta `/rates`).
- Tabla Drift `exchange_rates` (`schemaVersion = 2`) y pantalla completa de tasas (actuales, brecha, variación a 30 días, gráfico 7/30/90 días, skeleton, estado vacío y banners de antigüedad/sin conexión).

## Fase 2 — Sincronización de escrituras y primer módulo transaccional (completada)

- Motor de cola offline (`core/sync`) acoplado al endpoint de cambios incrementales en `ahorra-api`.
- Módulo de Gastos con escritura local y sincronización: resumen mensual USD/Bs, categorías por defecto y alta con conversión en vivo.

## Fase 3 — Módulos restantes de v1 y bloqueo local (completada)

- Compras con memoria de precio, plantillas por tienda, recomendación de compras, metas, tasas sin conexión y pantalla de desbloqueo local (PIN y huella).
- Desbloqueo probado en el teléfono: T5 y huella aprobadas; el PIN se borra al cerrar sesión desde Configuración (S14).

## Fase 4 — Cuentas y saldo disponible (siguiente)

- Tramo 1: cuentas manuales (efectivo y bancos) con saldo registrado en su moneda y con la tasa vigente al momento. El total disponible se calcula con la tasa actual sin recalcular los saldos guardados.
- Tramo 2: saldo de Binance por API de solo lectura (sin retiro ni trading), con la key cifrada en el backend y snapshots por consulta.

## Referencias externas

- Tareas y ADRs: proyecto **Rinde** (id `2`) en Keystone.
