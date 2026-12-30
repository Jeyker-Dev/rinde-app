# Compras con tasas sin conexión y refresh de tasas. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`) (app) y `main` de `ahorra-api` (contrato). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`, `pytest`. Keystone: F1 #152, F2 #153 (F3–F4 por crear).

## Specs

- **S1** Refresh de tasas también al volver a primer plano y al entrar a la pestaña Compras, no solo al abrir la app (`app_shell.dart`, línea 53). Así la app tiene las tasas de hoy antes de ir al súper, cuando hay internet.
- **S2** Comprar sin internet: si no hay tasa BCV y USDT de hoy en Drift, la compra usa la última tasa guardada con `value_date <= hoy` (BCV y USDT por separado). La fecha real de cada tasa queda guardada en `product_prices` (`bcvRateDate`, `usdtRateDate`), como exige `AGENTS.md`.
- **S3** La UI muestra la fecha de la tasa usada cuando no es de hoy, y el chip de tasas sigue marcando "outdated".
- **S4** Si no existe ninguna tasa guardada, la compra se bloquea con el mensaje actual (`ShoppingRatesUnavailableException`).
- **S5** Cambio de contrato en `ahorra-api`: `POST .../buy` acepta `bcv_rate`, `usdt_rate` y sus fechas opcionales. Si vienen, la API guarda esas tasas en vez de buscar las de hoy. Si no vienen, mantiene el comportamiento actual. Antes del cambio hay que confirmar que la API valida que la fecha de la tasa sea `<= fecha de la compra`.
- **S6** Decisión del usuario (2026-12-11, L4): los totales de compras usan la tasa guardada en cada compra, no la de hoy. Hoy `_compute_bought_totals` (`ahorra-api/src/app/shopping/service.py`, línea 143) recalcula con la tasa de hoy, lo que contradice la regla de `AGENTS.md` ("history is never recalculated"). Cambia los totales que ve el usuario en la API; es un contrato que otros consumen.
- **S7** Decisión del usuario (2026-12-11): la tasa de respaldo no tiene límite de antigüedad. La app siempre usa la última tasa guardada con `value_date <= hoy` y muestra su fecha (S3).

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| F1 | S1 | Antigravity (`rinde`), prompt `odd/prompts/T7-refresh-rates.md` | hecha, revisada por Claude (analyze sin issues y 348 tests en verde) | `ca1b74d` |
| F2 | S2, S3, S4 | Antigravity (`rinde`), prompt `odd/prompts/T9-offline-buy-rates.md` | hecha, revisada por Claude (analyze sin issues y 352 tests en verde; `isUsable` reemplazado por `hasUsableRates`) | `13908e3` |
| F3 | S6 | Antigravity (`ahorra-api`), prompt `odd/prompts/T8-api-bought-totals-rate.md` | hecha en rama `fix/shopping-bought-totals-rate`, revisada por Claude (diff, pytest 356 verdes, ruff y mypy limpios); diferencial contra `main` reportada por Antigravity, no repetida | `efe7982` |
| F4 | S5 | Antigravity (`ahorra-api`), prompt `odd/prompts/T10-api-buy-client-rates.md` | hecha en rama `feat/shopping-buy-client-rates` (apilada sobre `fix/shopping-bought-totals-rate`), revisada por Claude (pytest 373 verdes, ruff y mypy limpios). Mezclada en `main` de `ahorra-api` | `1294a30` |
| F4b | S5 | Antigravity (`rinde`), prompt `odd/prompts/T11-app-buy-send-rates.md` | hecha, revisada por Claude (analyze sin issues y 355 tests en verde). La app manda `bcv_rate`, `usdt_rate` y sus fechas en la acción `buy` | `0f04689` |
| F5 | S8 | Antigravity (`rinde`), prompt `odd/prompts/T12-app-bought-totals-rate.md` | hecha, revisada por Claude (analyze sin issues y 364 tests en verde). Vista previa de cierre con duplicación de lógica, ver nota | `4ed8d4d` |

F1 refresh de tasas en primer plano y al entrar a Compras. F3 totales de compras con la tasa guardada de cada compra (riesgo: contrato de la API; verificación independiente antes de cerrar). F2 y F4 quedan para después.

- **S8** Decisión (2026-12-11, confirmada por el usuario en L17): en la app, los totales de comprados (`computeShoppingListTotals`) usan la tasa guardada de cada compra, igual que S6 en la API. Los pendientes siguen con la tasa de hoy. Si falta la tasa guardada de un comprado, su total queda `null`, no `0`. `computeShoppingCloseExpense` no cambia en esta fase.

## Log

- **L1** (2026-12-09) Usuario: "ok pero que pasa si no se tiene internet entonces no funciona basicamente? si tenemos los valores de ayer porque no usar estos? veamos sobre esto que opciones hay para solucionar esto y que es lo mejor y porque".
- **L2** (2026-12-09) Usuario: "prefiero hacer las dos, que funcione sin internet es muy importante". Se abren S1 a S7. S6 y S7 quedan pendientes de confirmar.
- **L3** (2026-12-11) Usuario: "Sin límite". S7 queda confirmada.
- **L5** (2026-12-11) Hallazgo al revisar los commits de recomendaciones: `isUsable` (`shopping_providers.dart`, línea 44) incluye `!isStale`, así que con tasas de más de 12 h se bloquea comprar. Ese es el origen del error del teléfono. Se incluye la corrección en F2. Usuario: "Sí, armar F2". Prompt en `odd/prompts/T9-offline-buy-rates.md`. Aviso: hasta que F4 esté lista, la API rechazará o recalculará las compras hechas sin tasa de hoy al sincronizar.
- **L4** (2026-12-11) Usuario aprueba el plan: S6 confirmada (totales con la tasa guardada de cada compra). Orden: F1 y después F3 (API). F2, F4 después.
- **L17** (2026-12-30) Usuario: "Sí, confirmo S8". Queda confirmada la regla de totales de compras con la tasa guardada de cada compra, y el comprado sin tasa guardada muestra `null`. Se actualiza la fila de F4: la API ya está en `main`.
