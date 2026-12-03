# Base de datos

## Esquema actual

- Motor: Drift (`drift 2.34.4`, `drift_dev 2.34.0`) sobre SQLite.
- Versión actual: `schemaVersion = 4`.
- Claves foráneas activas en `beforeOpen` (`PRAGMA foreign_keys = ON`).
- Migraciones:
  - `v1 -> v2`: crea la tabla `exchange_rates` y sus índices (`ix_exchange_rates_kind_fetched_at`, `ix_exchange_rates_kind_value_date`).
  - `v2 -> v3`: crea `expense_categories`, `expenses` (con índice `ix_expenses_spent_on`), `sync_outbox` y `sync_state`.
  - `v3 -> v4`: crea `goals` y `goal_contributions` (con índice `ix_goal_contributions_goal_id_contributed_on`).

## Tablas de dominio

### `exchange_rates` (`ExchangeRates`)

Almacena los snapshots de tasas BCV y USDT/Bs replicados desde `ahorra-api` (`RateOut`).

| Columna | Tipo SQLite | Tipo Dart | Notas |
|---|---|---|---|
| `id` | `TEXT` (PK) | `String` | UUID del servidor; upsert idempotente por `id` |
| `kind` | `TEXT` | `String` | `'bcv'` o `'usdt'` |
| `value` | `TEXT` | `Decimal` | Convertido mediante `DecimalTextConverter` (sin `double`) |
| `value_date` | `TEXT` | `String` | Fecha calendario `YYYY-MM-DD` sin desfase de zona horaria |
| `origin` | `TEXT` | `String` | `'bcv_html'`, `'dolarapi'`, `'binance_p2p'` o `'manual'` |
| `status` | `TEXT` | `String` | `'confirmed'` o `'in_review'` |
| `fetched_at` | `INTEGER` | `DateTime` | Marca temporal UTC de consulta |

Índices:
- `ix_exchange_rates_kind_fetched_at (kind, fetched_at)`
- `ix_exchange_rates_kind_value_date (kind, value_date)`

### `expense_categories` (`ExpenseCategories`)

Copia local de `expense_categories` en `ahorra-api`. No almacena color (la app lo asigna por `id`).

| Columna | Tipo SQLite | Tipo Dart | Notas |
|---|---|---|---|
| `id` | `TEXT` (PK) | `String` | UUID fijo para las 4 categorías sembradas o UUID v4 |
| `name` | `TEXT` | `String` | Nombre visible |
| `archived_at` | `INTEGER` (nullable) | `DateTime?` | Marca temporal UTC si está archivada |
| `created_at` | `INTEGER` | `DateTime` | Marca temporal UTC |
| `updated_at` | `INTEGER` | `DateTime` | Marca temporal UTC |

### `expenses` (`Expenses`)

Copia local de `expenses` en `ahorra-api`, con vista previa local de tasas hasta confirmar con el servidor.

| Columna | Tipo SQLite | Tipo Dart | Notas |
|---|---|---|---|
| `id` | `TEXT` (PK) | `String` | UUID v4 generado en el cliente |
| `category_id` | `TEXT` (FK) | `String` | Referencia a `expense_categories.id` |
| `amount` | `TEXT` | `Decimal` | Convertido mediante `DecimalTextConverter` (2 decimales) |
| `currency` | `TEXT` | `String` | `'usd'` o `'ves'` |
| `spent_on` | `TEXT` | `String` | Fecha calendario `YYYY-MM-DD` |
| `note` | `TEXT` (nullable) | `String?` | Nota opcional (máximo 500 caracteres) |
| `bcv_rate_value` | `TEXT` (nullable) | `Decimal?` | Tasa BCV vigente para `spent_on` vía `DecimalTextConverter` |
| `bcv_rate_date` | `TEXT` (nullable) | `String?` | Fecha `YYYY-MM-DD` de la tasa BCV guardada |
| `usdt_rate_value` | `TEXT` (nullable) | `Decimal?` | Tasa USDT vigente para `spent_on` vía `DecimalTextConverter` |
| `usdt_rate_date` | `TEXT` (nullable) | `String?` | Fecha `YYYY-MM-DD` de la tasa USDT guardada |
| `deleted_at` | `INTEGER` (nullable) | `DateTime?` | Borrado suave UTC |
| `created_at` | `INTEGER` | `DateTime` | Marca temporal UTC |
| `updated_at` | `INTEGER` | `DateTime` | Marca temporal UTC |

Índices:
- `ix_expenses_spent_on (spent_on)`

### `goals` (`Goals`)

Copia local de `goals` en `ahorra-api`.

| Columna | Tipo SQLite | Tipo Dart | Notas |
|---|---|---|---|
| `id` | `TEXT` (PK) | `String` | UUID v4 generado en el cliente |
| `name` | `TEXT` | `String` | Nombre de la meta (1..50 caracteres) |
| `kind` | `TEXT` | `String` | `'savings'` o `'investment'` (obligatorio, sin default silencioso) |
| `target_usd` | `TEXT` | `Decimal` | Convertido mediante `DecimalTextConverter` (2 decimales) |
| `target_date` | `TEXT` (nullable) | `String?` | Fecha calendario `YYYY-MM-DD` opcional |
| `note` | `TEXT` (nullable) | `String?` | Nota opcional (máximo 500 caracteres) |
| `archived_at` | `INTEGER` (nullable) | `DateTime?` | Marca temporal UTC si está archivada |
| `deleted_at` | `INTEGER` (nullable) | `DateTime?` | Borrado suave UTC |
| `created_at` | `INTEGER` | `DateTime` | Marca temporal UTC |
| `updated_at` | `INTEGER` | `DateTime` | Marca temporal UTC |

### `goal_contributions` (`GoalContributions`)

Copia local de `goal_contributions` en `ahorra-api`, con vista previa local de tasas hasta confirmar con el servidor.

| Columna | Tipo SQLite | Tipo Dart | Notas |
|---|---|---|---|
| `id` | `TEXT` (PK) | `String` | UUID v4 generado en el cliente |
| `goal_id` | `TEXT` (FK) | `String` | Referencia a `goals.id` |
| `kind` | `TEXT` | `String` | `'deposit'` en Fase 3 |
| `amount` | `TEXT` | `Decimal` | Convertido mediante `DecimalTextConverter` (2 decimales) |
| `currency` | `TEXT` | `String` | `'usd'` o `'ves'` |
| `contributed_on` | `TEXT` | `String` | Fecha calendario `YYYY-MM-DD` |
| `note` | `TEXT` (nullable) | `String?` | Nota opcional (máximo 500 caracteres) |
| `bcv_rate_value` | `TEXT` (nullable) | `Decimal?` | Tasa BCV vigente para `contributed_on` vía `DecimalTextConverter` |
| `bcv_rate_date` | `TEXT` (nullable) | `String?` | Fecha `YYYY-MM-DD` de la tasa BCV guardada |
| `usdt_rate_value` | `TEXT` (nullable) | `Decimal?` | Tasa USDT vigente para `contributed_on` vía `DecimalTextConverter` |
| `usdt_rate_date` | `TEXT` (nullable) | `String?` | Fecha `YYYY-MM-DD` de la tasa USDT guardada |
| `deleted_at` | `INTEGER` (nullable) | `DateTime?` | Borrado suave UTC |
| `created_at` | `INTEGER` | `DateTime` | Marca temporal UTC |
| `updated_at` | `INTEGER` | `DateTime` | Marca temporal UTC |

Índices:
- `ix_goal_contributions_goal_id_contributed_on (goal_id, contributed_on)`

### `sync_outbox` (`SyncOutbox`) y `sync_state` (`SyncState`)

- `sync_outbox` (`seq` autoincremental, `entity`, `entity_id`, `operation` `'upsert'|'delete'`, `payload` JSON, `attempts`, `next_attempt_at`, `last_error`, `created_at`) registra mutaciones locales en orden de envío.
- `sync_state` (`key` PK, `value`) guarda metadatos de sincronización, incluido el cursor incremental `changes_cursor`.

## Reglas

- Todos los valores monetarios y de tasas se persisten como `TEXT` vía `DecimalTextConverter`.
- La consulta de la tasa BCV vigente filtra `value_date <= hoy` (hora de Caracas, `UTC-4`) y ordena por `value_date DESC, fetched_at DESC`, sin fallback a tasas futuras.
- Cada escritura de gastos, categorías, metas o aportes escribe la tabla local y su entrada en `sync_outbox` dentro de una única transacción Drift; un segundo `upsert` sobre el mismo `(entity, entity_id)` reemplaza el payload pendiente en su misma posición.
- Al recibir cambios desde `GET /sync/changes` o respuestas `2xx` de `PUT`, las categorías se aplican antes que los gastos y las metas antes que sus aportes (por clave foránea), las tasas del servidor reemplazan la vista previa local y un `deleted_at` del servidor prevalece descartando los envíos pendientes de ese `id` (ver [ADR-011](../decisions/ADR-011-client-sync-protocol.md)).
- Al cerrar sesión se borran los tokens en almacenamiento seguro, pero se conservan los datos locales de Drift (app de un solo usuario).
- Los archivos generados (`*.g.dart`) nunca se editan a mano.

## Riesgos conocidos

- Mantener `drift` en la rama `2.34.x` mientras Flutter fije `meta 1.17.0`, ya que `drift_dev >= 2.35` exige una versión más reciente de `meta`.
