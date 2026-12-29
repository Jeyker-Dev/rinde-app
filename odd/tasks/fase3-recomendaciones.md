# Recomendación de compras en la app (Fase 3, extensión). Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`. Keystone: por crear.

## Specs

- **S1** Calcular la recomendación en la app, sin llamar a la API, porque la pantalla debe funcionar offline (`AGENTS.md`: la UI lee solo desde Drift). Decisión del usuario (L3): "ok calculemos en la app".
- **S2** Reglas idénticas a `ahorra-api/docs/areas/shopping.md`, sección 6. Un producto entra si no está archivado y tiene al menos 2 fechas distintas de compra (`source = purchase`, en listas no eliminadas). `avg_interval_days` es el promedio de días entre fechas consecutivas, con 1 decimal. `next_due` es la última fecha más `round(avg_interval_days)` con `ROUND_HALF_EVEN`. Entra si `next_due <= hoy + days_ahead`. `suggested_quantity` es el promedio de las cantidades compradas. Orden: `next_due`, luego nombre, luego id.
- **S3** Horizonte fijo de 7 días (`days_ahead` por defecto de la API). La app no expone otro valor en esta fase.
- **S4** Totales estimados de la recomendación en USD, Bs (tasa BCV de hoy) y USDT a vender (tasa USDT de hoy), usando el último precio del producto, como `computeShoppingListTotals`. Si falta una tasa, el total queda `null`, nunca cero.
- **S5** Compras: las fechas salen de `product_prices` con `source = purchase` (`recordedOn`, `YYYY-MM-DD` en Caracas). Al desmarcar una compra la fila se borra, así que no cuenta.
- **S6** Pantalla "Compras – Lista sugerida" del diseño (`docs/areas/design.md`, filas 17 y 18), con su estado vacío "Todavía no hay compras registradas" cuando ningún producto cumple la regla. Texto de la UI en inglés (`AGENTS.md`).
- **S7** Dominio puro en `features/shopping/domain/`, sin Flutter, Drift ni HTTP. Las tasas llegan por puente en `lib/app/` (como `shoppingRatesProvider`); `features/shopping` no importa `features/rates`.
- **S8** Paridad con la API: los casos de `ahorra-api/tests/unit/app/shopping/service_test.py` de recomendaciones se repiten como pruebas de la app con los mismos datos y el mismo resultado.
- **S9** Fuera de alcance en esta fase: agregar sugeridos a una lista con un toque, historial de precio por producto, y sugerir productos desde tiendas (S10 de `fase3-compras.md`, v2).

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| R1 | S2, S3, S7, S8 | Antigravity | hecha | `88afe9e` |
| R2 | S4, S5, S7 | Antigravity | hecha | `e6f232a` |
| R3 | S5, S6 | Antigravity | hecha | `aba5234` |
| R4 | S1, S6 | Antigravity | hecha; revisada en el teléfono (Keystone #173 Done) | `aba5234` |

R1 cálculo puro de la regla de la API y pruebas de paridad. R2 lectura desde Drift de las fechas de compra y totales con tasas del puente. R3 pantalla y estado vacío. R4 entrada desde la pestaña Compras y revisión en el teléfono.

## Log

- **L1** (2026-12-09) Usuario: "ok calculemos en la app, ademas de esto ya tengo conectado el telefono asi que instala el apk para hacer la preuba y arma una lista paso por paso de las pruebas que haremos".
- **L2** (2026-12-09) Se revisó el estado: el teléfono aparece como `unauthorized` en `adb devices`. Hay que aceptar la depuración USB en el teléfono antes de instalar.
- **L3** (2026-12-09) Decisión: calcular en la app (S1). Pendiente para compilar el APK: la URL de la API (`API_BASE_URL`), que no está en el repo (`docs/01-architecture.md`, línea 39).
