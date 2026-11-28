# Frontend

## Convenciones

- **Riverpod 3**: `Provider`, `NotifierProvider`, `AsyncNotifierProvider` y `StreamProvider` escritos a mano (sin `riverpod_generator`). El composition root en `lib/app/app_providers.dart` conecta los adaptadores de `features/` hacia los puertos de `core/`.
- **Repositorios y puertos**: las interfaces viven en `domain/` (Dart puro) y las implementaciones con Drift/Dio en `data/`.
- **Precisión decimal**: montos y tasas usan `Decimal` (`decimal`) de punta a punta. La única conversión a `double` ocurre dentro de `RateHistoryChart` (`fl_chart`) para coordenadas del lienzo.
- **Reloj de la app**: `currentTimeProvider` relee la hora cada minuto; la antigüedad de las tasas, el aviso de tasa vieja (más de 12 h, según el `fetched_at` más antiguo entre BCV y USDT) y la fecha de hoy en Caracas se actualizan aunque la pantalla siga abierta.
- **Errores inesperados**: no se silencian. El refresco de tasas los relanza y el login los entrega a `FlutterError.reportError` y muestra un mensaje genérico.
- **Formato `es_VE`**: `lib/core/money/money_format.dart` usa `DecimalFormatter` + `NumberFormat` con locale `es_VE` (miles `.`, decimales `,`, porcentajes `"12,3 %"`).
- **Tema y tipografía**: `AhorraTheme` (`lib/core/ui/ahorra_theme.dart`) implementa el design system Mercado de `stitch-design.md`: modo claro por defecto (`ThemeMode.light`) y paleta oscura de referencia, con los hex exactos del documento en `ColorScheme` y en `AhorraColors` (incluye `priceTag` y `onPriceTag`, que se mantiene oscuro en ambos modos). Fuentes locales en `assets/fonts/`: `Manrope` (titulares), `Inter` (cuerpo) y `DM Mono` (montos). Todo monto o tasa usa `AhorraTheme.money(...)`, que aplica DM Mono con cifras tabulares; `displayLarge` ya es DM Mono 32/500.
- **Cortes de línea**: los grupos cortos que no deben partirse (`14 h ago`, `USDT/Bs 300,00`) pasan por `keepTogether` (`lib/core/ui/keep_together.dart`), que usa espacios no separables; así una línea solo corta entre grupos.
- **Componentes de Mercado**: `PriceTag` (etiqueta amarilla con esquina recortada, texto oscuro y DM Mono; mide lo que su texto) y `TicketCard` (tarjeta con borde inferior dentado, para la lista de compras y la `SellUsdtCard`) viven en `lib/core/ui/`. Los montos grandes que no deben partirse usan `FittedBox` con `BoxFit.scaleDown`.
- **Permisos Android**: `android/app/src/main/AndroidManifest.xml` declara `INTERNET` para builds release.
- **Tests de arquitectura**: `test/architecture/layer_dependencies_test.dart` verifica aislamiento de `domain/`, no importación entre features y ausencia de `double` en dominio y dinero.

## Estado actual por módulo

| Módulo | Estado | Notas |
|---|---|---|
| `auth` | Implementado (Fase 1) | Login de sesión única, `SecureStorageTokenStore`, refresh rotativo single-flight y logout best-effort |
| `navigation` | Implementado (Fase 1) | `go_router` con `StatefulShellRoute` (5 pestañas) y `/rates` sin barra inferior |
| `home` | Base (Fase 1) | `RateChip`, `StaleRateBanner` y menú con cierre de sesión; tarjetas de resumen en Fase 2+ |
| `rates` | Implementado (Fase 1) | Lectura exclusiva desde Drift, refresco desde API, variación 30d, brecha, gráfico 7/30/90d y lista de actualizaciones |
| `income` | Placeholder | Pestaña y ruta listas para Fase 2+ |
| `shopping` | Placeholder | Pestaña y ruta listas para Fase 2+ |
| `expenses` | Placeholder | Pestaña y ruta listas para Fase 2+ |
| `goals` | Placeholder | Pestaña y ruta listas para Fase 2+ |

## Deuda técnica / pendientes

- **Cola de sincronización de escrituras (`core/sync`)**: diferida a Fase 2 junto con el primer módulo de escritura y el endpoint de cambios incrementales en `ahorra-api`.
- **Pantalla de desbloqueo local (PIN / biometría)**: fuera de Fase 1; pendiente para fase posterior.
- **Módulos de negocio**: resumen completo en `Home`, `Income`, `Shopping`, `Expenses` y `Goals`.
