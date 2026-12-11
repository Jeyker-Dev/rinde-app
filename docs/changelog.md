# Changelog

## 2026-12-11

- **Refresco automático de tasas al volver a primer plano y al entrar a Compras (Fase 3 F1)**: al regresar la app a primer plano (`AppLifecycleState.resumed`) o entrar a la pestaña `Shopping` desde la barra inferior, `AppShell` (`lib/app/app_shell.dart`) solicita un refresco de tasas en segundo plano reutilizando `RatesRefreshController.refresh()`, ignorando llamadas concurrentes y manteniendo el respaldo sin conexión sin mostrar errores (commit `ca1b74d`).

## 2026-12-09

- **Cerrar una lista de compras como gasto (Fase 3 T4)**: se agregó `closeList` en `DriftShoppingRepository` (transaccional en Drift: primero el gasto y después la lista cerrada con `closed_at` y `expense_id`, y encolado de la acción `close` vía `SyncQueue.enqueueAction`), el id determinístico del gasto con `uuid5` sobre el namespace de `ahorra-api` para que un reintento no duplique el gasto, la función pura `computeShoppingCloseExpense` (suma directa si las compras comparten moneda, conversión de USD a Bs con la tasa BCV en `spent_on` si son mixtas, redondeo half-even único), el puente `ShoppingExpenseGateway` en `features/shopping/domain/` implementado en `lib/app/` (`AppShoppingExpenseGateway`) para que compras no importe `expenses`, la hoja `CloseListSheet` desde `Finish shopping` con selector de categoría obligatorio, y la lista cerrada de solo lectura con `Closed on <fecha>` (commit `c109961`).
- **Modo compra y totales en USD, Bs y USDT para listas de compras (Fase 3 T3)**: se agregaron `buyItem` y `unbuyItem` en `ShoppingRepository` / `DriftShoppingRepository` (registro transaccional en Drift con precio histórico en `product_prices`, tasas BCV y USDT vigentes hoy, conservación de `bought_at` al corregir, restauración de `last_price` al revertir y encolado de acciones `buy`/`unbuy` vía `SyncQueue.enqueueAction`), la función pura `computeShoppingListTotals` con redondeo half-even único a 2 decimales, `shoppingRatesProvider` en `app_providers.dart` y el modo compra en `ShoppingListDetailScreen` con checkboxes de 48 dp, confirmación inline de precio (moneda seleccionable y precio anterior tachado en `on-surface-muted`), sección `Bought`, ticket `SellUsdtCard`, barra fija `ShoppingSummaryBar` (`Go to store` y `Finish shopping` deshabilitado hasta T4) y `StaleRateBanner` omitiendo montos en Bs/USDT cuando faltan tasas o están vencidas (commit `1ec12de`).
- **Acciones POST en la cola de sincronización para compras (Fase 3 T1c)**: se agregó `SyncQueue.enqueueAction` (guardado en `sync_outbox.operation` como `action:<nombre>` en orden estricto de `seq` sin colisionar con `upsert` ni `delete`), `SyncApi.post` / `DioSyncApi.post` y el despacho `POST <resourcePath>/<action>` en `SyncEngine._push` con las mismas reglas de éxito, reintento y bloqueo `4xx` que `PUT` (manteniendo el `404` como completado solo en `DELETE`), dejando `ShoppingListItemSyncHandler` listo para enviar `buy` y `unbuy` en T3 incluso si la fila local ya fue removida (commit `c75cfd3`).

## 2026-12-08

- **Listas de compras e ítems desde la pestaña Shopping (Fase 3 T2)**: se reemplazó el placeholder de `/shopping` (`ShoppingScreen`) por la lista offline-first de listas abiertas desde Drift con conteo de ítems pendientes y creación mediante hoja inferior (`ListFormSheet`), y se agregó la pantalla de detalle en `/shopping/:listId` (`ShoppingListDetailScreen`, sin barra inferior) para renombrar listas abiertas, agregar productos con autocompletado insensible a mayúsculas o crear productos nuevos con nombre y unidad (`AddProductSheet`), ajustar cantidades positivas a 3 decimales con stepper de 48 dp o editor (`EditQuantitySheet`) y quitar ítems pendientes con swipe y snackbar de deshacer, respaldado por `watchList`, `renameList`, `updateItemQuantity` y `removeItem` en `ShoppingRepository` (commit `1f2ec05`).
- **Payload opcional en borrados de sincronización para ítems de compras (Fase 3 T1b)**: se extendió `SyncQueue.enqueueDelete` y `SyncEngine._push` en `core/sync` para transportar y decodificar un `payload` opcional al borrar (manteniendo `{}` por defecto para gastos y listas), se incluyó `list_id` en `shoppingListItemUpsertPayload` (`DriftShoppingRepository.addItem`) y se precisó el error de `ShoppingListItemSyncHandler.resolveResourcePath` cuando falta `list_id`, habilitando la sincronización tras el borrado físico local de ítems en T2 (commit `187a220`).

## 2026-12-07

- **Tablas y sincronización de compras y productos en Drift (Fase 3 T1)**: se agregaron las tablas `products`, `product_prices`, `shopping_lists` y `shopping_list_items` (`schemaVersion` 5, migración desde v4), el dominio puro Dart en `lib/features/shopping/domain/`, `DriftShoppingRepository` y los handlers de sincronización en `core/sync` (`ProductSyncHandler`, `ShoppingListSyncHandler`, `ShoppingListItemSyncHandler` y `ProductPriceSyncHandler` de solo lectura) sin interfaz gráfica ni flujos de compra o cierre todavía (commit `c39f2f7`).

## 2026-12-03

- **Tablas y sincronización de metas en Drift (Fase 3 T1)**: se agregaron las tablas `goals` y `goal_contributions` (`schemaVersion` 4, migración desde v3), el dominio puro Dart de metas y aportes, `DriftGoalsRepository` y los handlers de sincronización en `core/sync` (`GoalSyncHandler` y `GoalContributionSyncHandler`) sin interfaz gráfica todavía.
- **Cálculo de progreso de metas en el dominio (Fase 3 T2)**: se agregaron `GoalProgress`, `GoalWithProgress` y la función pura `computeGoalProgress` en `lib/features/goals/domain/goal_progress.dart` usando `Decimal` (sin `double`), con suma exacta de aportes en USD/Bs según la tasa BCV guardada en cada aporte, redondeo half-even a 2 decimales y equivalentes opcionales en Bs a las tasas BCV y USDT recibidas por parámetro.
- **Pantalla de lista de metas (Fase 3 T3)**: se reemplazó el placeholder de `/goals` (`GoalsScreen`) por la lista offline-first desde Drift agrupada en `Savings` e `Investment` (ordenadas por nombre e id), resumen total en el componente compartido `MoneyTriple`, tarjetas `GoalProgressCard` con barra de progreso y equivalentes en Bs, estado vacío, skeleton de carga y `StaleRateBanner` cuando falta una tasa o está desactualizada (con los botones de crear meta y agregar aporte deshabilitados hasta T4 y T5).
- **Formulario para crear metas (Fase 3 T4)**: se agregó la pantalla `New goal` (`CreateGoalScreen`) en `/goals/new` y se habilitaron los botones `New goal` y `Create goal` en `/goals`, permitiendo crear metas de ahorro o inversión (`Savings` / `Investment`) en USD con fecha límite opcional, nota opcional y validación inline antes de guardar en Drift y encolar la sincronización (sin editar ni archivar metas, y manteniendo `Add contribution` deshabilitado hasta T5).

## 2026-11-30

- **Gastos y sincronización offline (Fase 2)**: se agregó el módulo de Gastos (`/expenses` con resumen mensual USD/Bs, desglose por categoría, filtros y lista por día, y `/expenses/add` con conversión en vivo), la siembra de las 4 categorías por defecto y la cola `core/sync` con envío/recepción incremental disparada al iniciar, tras cada escritura y con pull-to-refresh.

## 2026-11-28

- **Texto grande (200 %)**: en Tasas, las tarjetas BCV y USDT se apilan cuando no entran lado a lado, la fecha ya no se parte y las opciones del selector de rango quedan en una línea. El `RateChip` de Inicio y la antigüedad de cada tasa solo cortan entre grupos (`BCV …` · `USDT/Bs …` · `14 h ago`), y el lector de pantalla lee el chip una sola vez.

## 2026-11-27

- **Tema Mercado en Flutter**: la app pasa al design system Mercado de `stitch-design.md`: modo claro por defecto (papel crema, verde billete) y paleta oscura de referencia, montos y tasas en DM Mono (fuente empaquetada en `assets/fonts/`, licencia OFL), nuevos componentes `PriceTag` y `TicketCard`, y nombre visible **Rinde** en el login, el título de la app y la etiqueta de Android.
- **Diseño en Stitch (Mercado)**: se aplicó el design system **Mercado** (`assets/e5fae29435844a85ad9ce80bd4f5844b`, modo claro con papel crema, verde billete, `PriceTag` amarillo, borde de ticket dentado en compras y `SellUsdtCard`, montos en DM Mono y colores claros de categoría) a las 14 pantallas aprobadas en Stitch, guardando sus capturas actualizadas en `docs/areas/screens/`.

## 2026-11-25

- **Acceso y sesión**: se agregó la pantalla de login de sesión única (`/login`), almacenamiento seguro de tokens (`flutter_secure_storage`), cliente HTTP `Dio` con refresco rotativo single-flight ante `401`, redirección reactiva según estado de autenticación y cierre de sesión desde el menú de Inicio.
- **Navegación base**: se implementó el shell con barra inferior de 5 pestañas (`Home`, `Income`, `Shopping`, `Expenses`, `Goals`) y rutas placeholder para los módulos pendientes.
- **Pantalla de tasas (`/rates`)**: se añadió la tabla `exchange_rates` en Drift (`schemaVersion` 2), sincronización desde `/rates/latest` y `/rates`, cálculo de variación a 30 días y brecha BCV/USDT con `Decimal`, gráfico de historial (7, 30 y 90 días), lista de últimas actualizaciones, `RateChip` en Inicio y avisos de tasa desactualizada (`> 12 h`) o sin conexión (`StaleRateBanner`).
