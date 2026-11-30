# ADR-011: Client sync protocol

- **Date:** 2026-11-30
- **Status:** Accepted

## Context

Rinde es una app offline-first (ADR-008): toda lectura de la UI sale de Drift y toda escritura local se guarda primero en Drift antes de enviarse a `ahorra-api`. El backend ya expone recursos de gastos con IDs UUID generados en el cliente (`PUT /expenses/categories/{id}`, `PUT /expenses/{id}`, `DELETE /expenses/{id}`) y un endpoint incremental `GET /sync/changes?since=...`.

La base local ejecuta `PRAGMA foreign_keys = ON`, los errores `4xx` de `ahorra-api` llegan como texto libre en `{"detail": "..."}` sin código máquina, y el servidor no implementa control de versiones ni `If-Match`. Se necesitaba fijar un protocolo determinista de envío, recepción, reintentos y resolución básica de conflictos en `core/sync`.

## Decision

1. **Orden estricto por clave foránea:** la cola `sync_outbox` procesa los envíos en orden creciente de `seq` y los handlers se registran con `expense_category` antes que `expense`. Tanto el push como el pull aplican categorías antes que gastos dentro de la transacción Drift.
2. **Coalescencia y ejecución única (`single-flight`):** `SyncEngine.sync()` permite una sola corrida activa. Si llegan una o más solicitudes mientras hay una corrida en vuelo, se marcan para ejecutar a lo sumo una corrida adicional de forma secuencial al terminar la actual, evitando carreras concurrentes.
3. **Reglas de envío y reintento (push):**
   - Cada escritura local y su entrada en `sync_outbox` se confirman en una misma transacción Drift. Un segundo `PUT` sobre el mismo `(entity, entity_id)` reemplaza el payload pendiente manteniendo su lugar en la cola.
   - Respuesta `2xx`: se elimina la entrada de `sync_outbox` y, si hay cuerpo, se aplica la fila devuelta por el servidor (reemplazando la vista previa local de tasas por los valores oficiales).
   - `DELETE` con `404`: significa que el servidor nunca vio el recurso; cuenta como completado y se elimina de `sync_outbox`.
   - Cualquier otro `4xx` (incluidos `409`): bloquea únicamente esa fila durante `1 hora` (`next_attempt_at = now + 1 h`, guardando `attempts` y `last_error`) y la corrida continúa con el resto de la cola.
   - Sin red o `5xx` (`SyncNetworkException`): detiene la corrida de inmediato sin bloquear las filas (`next_attempt_at` permanece `null`, incrementando `attempts` solo en la fila que falló) para reintentar en el próximo disparador, sin mostrar error al usuario.
4. **Pull incremental y cursor:** tras el push, se consulta `GET /sync/changes?since=<cursor>` usando el valor guardado en `sync_state` (`changes_cursor`). El servidor devuelve filas con `since < updated_at <= now - 30s` y un `next_cursor` UTC que se persiste junto con los cambios en una única transacción Drift.
5. **Precedencia ante conflictos:**
   - Un borrado del servidor (`deleted_at != null`) gana siempre sobre escrituras locales pendientes: descarta las entradas pendientes en `sync_outbox` para ese `id` y guarda la fila borrada.
   - Para filas no borradas en el servidor que todavía tienen envíos pendientes en `sync_outbox`, el pull omite sobrescribir la copia local hasta que la cola termine de enviarse.
6. **Disparadores:** la sincronización se dispara tras el primer frame al iniciar con sesión activa (después de sembrar las categorías por defecto), después de cada escritura local en el repositorio y al hacer pull-to-refresh en Gastos.

## Alternatives considered

- **Distinguir tipos de `409` por texto del mensaje (`RateNotAvailableForDate` vs `ExpenseDeleted`):** rechazado porque `ahorra-api` no expone códigos de error estables en el payload (`{"detail": texto}`); acoplarse al texto en inglés sería frágil.
- **Descartar llamadas superpuestas a `sync()` sin seguimiento:** rechazado porque una escritura hecha mientras una corrida está en vuelo quedaría sin enviarse hasta el siguiente reinicio o pull-to-refresh.
- **Escuchar cambios en la tabla `sync_outbox` para disparar el sync:** rechazado porque los borrados y bloqueos del propio `SyncEngine` también mutan `sync_outbox` y podrían provocar bucles cuando haya filas bloqueadas por 1 hora.

## Consequences

- **Límites conocidos:** el servidor no tiene control de versiones (`version` / `If-Match`), por lo que gana la última escritura recibida por la API; además, al no haber códigos de error, cualquier `409` (como tasa faltante o gasto ya borrado) se trata de forma uniforme como `4xx` con espera de 1 hora.
- **Impacto:** las features permanecen aisladas de `core/sync` y de la API; la composición de disparadores vive en `lib/app/` y toda la UI sigue leyendo exclusivamente desde Drift.
