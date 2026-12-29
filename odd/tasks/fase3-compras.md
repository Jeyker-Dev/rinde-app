# Fase 3 (3/3): compras, lista y compra. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`. Keystone: tarea #105.

## Specs

- **S1** Roadmap (`docs/roadmap.md`, línea 25): "Compras con memoria de precio, recomendación de compras, metas y pantalla de desbloqueo local (PIN/biometría)". Alcance reducido en L2: ver S3.
- **S2** Diseño aprobado (`docs/areas/design.md`, filas Compras – Lista sugerida, Compras – Lista sugerida: Vacío, Compras – En el súper, Inicio): lista tipo ticket con borde dentado, `RateChip`, `PriceTag` en último precio unitario, steppers 48 dp, swipe para quitar, `SellUsdtCard` con total y USDT a vender, barra fija "Ir al súper" y "Finalizar compra", estado vacío con "Todavía no hay compras registradas" y "Registrar compra". El diseño trae copy en español; la UI se escribe en inglés según `AGENTS.md`.
- **S3** Alcance decidido por el usuario (L2): "Lista y compra (Recomendado)". Incluye crear y editar listas abiertas, agregar y quitar ítems pendientes, marcar y revertir compras, ver totales estimados y comprados, y cerrar la lista como gasto. **No** incluye la pantalla de recomendaciones ni el historial de precio por producto.
- **S4** Reglas del proyecto (`AGENTS.md`): cada monto guarda su moneda y la tasa vigente al registrarlo; el historial nunca se recalcula; nunca `double` para dinero; la UI lee solo desde Drift; `features` no se importan entre sí; `domain/` es Dart puro.
- **S5** Contrato de la API (`ahorra-api`, `docs/areas/shopping.md`, ya Done en Fase 4): listas con `id`, `name`, `status` (`open`|`closed`), `closed_at`, `expense_id`, `deleted_at`; ítems con `id`, `list_id`, `product_id` (único por lista), `quantity` (> 0, 3 decimales), `status` (`pending`|`bought`), `bought_price`, `bought_currency`, `bought_at`. Endpoints bajo `/shopping/lists` y `/products`.
- **S6** Reglas de la API que la app refleja: compra y reverso son idempotentes por ítem; el total usa tasas BCV y USDT vigentes hoy y redondea a 2 decimales con `ROUND_HALF_EVEN`; cerrar la lista crea un gasto con id determinístico, y cerrar sin ítems comprados falla (`NothingBought`). Una lista cerrada no se reabre.
- **S7** Decisión (L4): los productos se crean desde la pantalla de lista escribiendo el nombre, con autocompletado sobre el catálogo propio (comparación sin distinguir mayúsculas, como exige la API). Al crear, solo se piden nombre y unidad (`unit`, `kg` o `l`); el precio no se pide ahí. El precio se confirma al marcar la compra (S6), como en `docs/00-vision.md` (v1). No hay pantalla de catálogo aparte en esta fase.
- **S8** Decisión (L4): productos, listas, ítems y precios de compra se sincronizan con el mismo patrón que metas (`core/sync`, Drift primero). Las entidades son `SyncProductOut`, `SyncShoppingListOut`, `SyncShoppingListItemOut` y `SyncProductPriceOut` de `ahorra-api/src/app/sync/schemas.py`. `product_prices` se sincroniza aunque su pantalla (historial) quede fuera, para no perder datos que la API ya guarda.
- **S10** Pendiente para v2 (no entra en esta fase): sugerir productos desde los catálogos de las tiendas (Tu Zona Market y Rio Supermarket). Según `docs/00-vision.md` (v2 y "Fuera de alcance"), solo puede usar APIs JSON públicas, no scraping de HTML.
- **S9** Límite de dependencias: `features/shopping` no importa `features/expenses` ni `features/rates`. Cerrar la lista crea un gasto, así que la conexión va en `lib/app/` (como `goalsRatesProvider`); la decisión de cómo se hace se toma en T4.

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| T1 | S4, S5, S6, S8 | Antigravity | hecha (`flutter analyze` sin issues, 257 tests en verde) | `c39f2f7` |
| T1b | S8 (corrección de sync, ADR-011) | Antigravity | hecha (`flutter analyze` sin issues, 265 tests en verde) | `187a220` |
| T2 | S2, S3, S7 | Antigravity | hecha (`flutter analyze` sin issues, 285 tests en verde) | `1f2ec05` |
| T1c | S8 (acciones buy/unbuy en sync, ADR-011) | Antigravity | hecha (`flutter analyze` sin issues, 293 tests en verde) | `c75cfd3` |
| T3 | S2, S3, S4, S6 | Antigravity | hecha (`flutter analyze` sin issues, 309 tests en verde) | `1ec12de` |
| T4 | S3, S6, S9 | Antigravity | hecha (`flutter analyze` sin issues, 326 tests en verde) | `c109961` |

T1 tablas Drift `products`, `shopping_lists`, `shopping_list_items` y sus handlers de sincronización; dominio puro. T2 lista abierta, ítems pendientes y creación de producto desde la lista. T3 modo compra: marcar, corregir y revertir; totales estimados y comprados con `SellUsdtCard`. T4 cerrar la lista como gasto mediante un puente en `lib/app/`.

## Log

- **L1** (2026-12-03) Usuario: "empieza con compras". Se revisó `ahorra-api/docs/areas/shopping.md`: la API de compras ya está completa (Fase 4, Done).
- **L2** (2026-12-03) Usuario, respondiendo la pregunta de alcance: "Lista y compra (Recomendado)". Se excluyen recomendaciones e historial de precio. El roadmap (S1) los nombra; esta fase no los incluye.
- **L3** (2026-12-03) Keystone #105 pasa a Doing. Pendiente: confirmar S7 y S8 con el usuario antes de T1.
- **L4** (2026-12-03) Usuario: "sigamos con el plan que tenemos" tras revisar opciones de carga. Se fijan S7 (autocompletado, precio al comprar) y S8 (sync como metas, incluido `product_prices`). Se anota S10: sugerir productos desde tiendas queda para v2, por el criterio de scraping de `docs/00-vision.md`. Siguiente paso: T1.
- **L5** (2026-12-07) Antigravity se detuvo al preparar T2: el sync no puede borrar un ítem de lista anidado (`list_id` se pierde en el delete y en un upsert hecho sin conexión). Usuario: "ok dame el prompt para antigravity entonces y acomodar esto". Se decide extender `core/sync/` con payload opcional en `enqueueDelete` y agregar `list_id` al upsert de ítems. Se prepara T1b en `odd/prompts/T1b-sync-delete-payload.md`. T2 queda después de T1b.
