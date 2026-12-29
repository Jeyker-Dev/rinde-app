# Fase 2: cola de sincronización y Gastos

Objetivo: primera escritura offline-first (Drift → cola `core/sync` → `ahorra-api`) con el módulo Gastos. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`) (desde `fix/text-scale-200`). Estrategia de entrega: `ask-on-risk`, cadena `stacked-to-main` (elegida por el usuario el 2026-11-28). Tests: `flutter test`, `flutter analyze`.

## Specs

- **S1** Pedido del usuario: "dale, arrancá con los arreglos y después Gastos". Alcance según la tarea #87 de FunWork: "core/sync: cola offline que envía a ahorra-api las escrituras guardadas primero en Drift y reintenta cuando hay conexión; lectura de cambios incrementales desde la API."
- **S2** Tarea #87: "Módulo Gastos: registrar gastos en Bs o USD guardando la tasa vigente, listarlos por mes y categoría, leyendo solo desde Drift."
- **S3** Tarea #87: "Pantallas según las aprobadas en Stitch (Gastos y Agregar gasto) con el tema Mercado."
- **S4** Tarea #87: "Tests de las reglas y de la cola; flutter analyze y flutter test en verde."
- **S5** Contrato de `ahorra-api` (mapeado el 2026-11-28, `src/app/expenses/api.py`, `src/app/sync/api.py`):
  - `PUT /expenses/{id}` con UUID del cliente y body `{category_id, amount, currency: "usd"|"ves", spent_on: YYYY-MM-DD, note}`; `201` crea, `200` actualiza o repite sin cambios. `DELETE /expenses/{id}` es borrado suave; `404` si el servidor nunca vio el id.
  - `PUT /expenses/categories/{id}` con `{name}` (1–50, único sin distinguir mayúsculas); sin color ni categorías sembradas.
  - El servidor guarda `bcv_rate_value/date` y `usdt_rate_value/date` vigentes para `spent_on`; el cliente no envía tasa. `409 RateNotAvailableForDate` si falta.
  - `409 ExpenseDeleted` en un PUT sobre un gasto borrado; `409 CategoryArchived`; `404 CategoryNotFound`.
  - `GET /sync/changes?since=<ISO-8601 UTC>` devuelve filas con `since < updated_at <= now-30s` y `next_cursor`; sin paginación; gastos borrados llegan como filas con `deleted_at`.
- **S6** Reglas del proyecto (`AGENTS.md`): la UI lee solo de Drift; las escrituras van primero a Drift y después a la cola; cada monto guarda moneda y tasa vigente al registrarse y el historial no se recalcula; nunca `double` para dinero; UI en inglés.
- **S7** Decisión del usuario (2026-11-28): "Seed the 4 defaults". La app siembra Groceries, Services, Health y Transport con UUID fijo (uuid5 del nombre) y colores #4F46E5, #BE185D, #A21CAF, #C2410C; las categorías nuevas toman un color de la paleta.

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| T1 | S1, S5, S6 | inline | hecha, verificada (PASS, sin bloqueos) | `b36056b` |
| T2 | S1, S4, S5 | inline | hecha, commiteada; verificador pendiente | ver log |
| T3 | S1, S5 | inline | hecha junto con T2 (`SyncEngine`) | — |
| T4 | S2, S5, S6, S7 | Antigravity | hecha, revisada por Claude (aprobada con observaciones) | `54dfeca` |
| T5 | S2, S3 | Antigravity | hecha, revisada por Claude (aprobada: analyze y tests en verde) | `3c89357` |
| T6 | S2, S3 | Antigravity | hecha, revisada por Claude (analyze y tests en verde) | `51f3c07` |
| T7 | S1, S4 | Antigravity | hecha, revisada por Claude (analyze y tests en verde) | `eca1f70`, `c00f433` |

- **T1** Drift `schemaVersion` 3: tablas `expense_categories`, `expenses`, `sync_outbox` y `sync_state` (cursor), con migración desde la versión 2 y su test. Riesgo: ítem 1 (migración).
- **T2** Envío (`core/sync`): procesa la cola en orden con categorías antes que gastos; reintenta con espera creciente si falla la red; `404` en DELETE de un id nunca enviado cuenta como hecho; `409 ExpenseDeleted` es final; `409 RateNotAvailableForDate` queda bloqueado y se reintenta más tarde. Riesgo: ítem 4 (concurrencia: un solo procesador en vuelo).
- **T3** Recepción (`core/sync`): `GET /sync/changes` con el cursor guardado, upsert de categorías y gastos en Drift; una fila con envío pendiente en la cola no se pisa hasta que se envíe.
- **T4** Gastos `domain` y `data`: registrar, editar y borrar escribiendo en Drift y encolando; vista previa de la tasa desde `exchange_rates`; categorías (según S7).
- **T5** Pantalla Gastos: total del mes en MoneyTriple, desglose por categoría, chips de filtro, lista por día con monto original y tasa guardada, FAB "Add expense".
- **T6** Pantalla Agregar gasto: selector Bs/USD, monto con conversión en vivo, categorías, nota, fecha, botón fijo.
- **T7** Disparadores de la sincronización (arranque, después de escribir, pull-to-refresh), docs y ADR del protocolo de cliente en FunWork.

Ruta: todo inline (no hay unidades paralelas independientes; T2–T6 dependen de T1). Verificador independiente al cerrar T1 y T2 por los ítems de riesgo.

## Log

- **L1** (2026-11-28) Pedido: "dale, arrancá con los arreglos y después Gastos". Los arreglos se cerraron en la tarea #86 (commit `ea626af`).
- **L2** (2026-11-28) Mapa de la API hecho por un explorador de solo lectura (S5). Huecos: no hay categorías sembradas ni color; DELETE previo al primer envío da `404`; no se puede "desborrar"; sin control de versión (gana la última escritura).
- **L3** (2026-11-28) Pronóstico: unas 2.500 líneas, por encima de las 400. Antes del commit que las supere hay que elegir la estrategia de cadena (`stacked-to-main` o `feature-branch-chain`).
- **L4** (2026-11-28) Usuario: "Seed the 4 defaults" (S7).
- **L5** (2026-11-28) T1 commiteada (`b36056b`). Verificador independiente: PASS en upgrade real v2→v3, igualdad con instalación nueva, sin `double`, 58 tests. Advertencias: aplicar categorías antes que gastos al bajar (cubierto por el orden de handlers); futuras migraciones que reconstruyan `expense_categories` deben apagar foreign keys.
- **L6** (2026-11-28) T2/T3: la API devuelve errores como `{"detail": texto}` sin código, así que la cola no distingue tipos de `409`: todo `4xx` bloquea la fila 1 h (salvo DELETE `404`, que cuenta como hecho); sin red o `5xx` corta la corrida sin marcar filas. Un borrado del servidor gana y descarta los envíos pendientes de ese id. Tests de `DioSyncApi` escritos después del código (no se observó RED).
- **L8** (2026-11-28) Usuario: "sera stacked to master". También señaló que la ejecución de código debía hacerse con Antigravity en lugar de hacerla Claude; pendiente de confirmar cómo seguir.
- **L9** (2026-11-28) Usuario: "hace el commit y luego dame el prompt de la siguiente tarea". T2/T3 se commitean tal como están; desde T4 la implementa Antigravity con prompts preparados por Claude, y Claude revisa lo entregado.
- **L7** Línea acumulada: unas 750 líneas con T2/T3, por encima de 400. Pendiente: elegir estrategia de cadena antes de ese commit.
- **L10** (2026-11-28) Revisión de T4 (`54dfeca`, Antigravity): `flutter analyze` limpio y 87 tests en verde, corridos por Claude; cada escritura y su envío a la cola van en una transacción; payload según S5; los handlers parsean decimales como texto; las categorías por defecto tienen id fijo. Observaciones, sin bloqueo: (1) `updateExpense` con otra fecha deja la vista previa de tasa del día anterior hasta que sincroniza; (2) `updateExpense` sobre un gasto borrado o inexistente no hace nada en silencio. Pendiente: el verificador independiente de la cola (T2).
- **L11** (2026-11-30) Revisión de T5 (`3c89357`, Antigravity): `flutter analyze` sin issues y `flutter test` en verde, corridos por Claude; los 10 archivos del reporte coinciden con el commit. Sin `double` para dinero (los únicos usos son de layout). El reporte traía las salidas vacías: se verificó corriendo los comandos. Prompt de T6 en `odd/prompts/T6-add-expense-screen.md`.
