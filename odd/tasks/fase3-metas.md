# Fase 3 (2/3): metas de ahorro (crear y aportes)

Objetivo: crear metas de ahorro en USD y registrar aportes en USD o Bs, leyendo solo desde Drift. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`. Keystone: tarea #104.

## Specs

- **S1** Roadmap (`docs/roadmap.md`): "metas" forma parte de Fase 3, junto a compras y desbloqueo.
- **S2** Diseño aprobado (`docs/areas/design.md`, pantallas Metas y Metas – Vacío): total ahorrado en `MoneyTriple`, tarjetas `GoalProgress` con barra de progreso, equivalentes en BCV y USDT, botón "Agregar aporte", botón "+ Nueva meta". Estado vacío con "Todavía no tienes metas" y "+ Crear meta". El diseño trae copy en español; la UI se escribe en inglés según `AGENTS.md`.
- **S3** Alcance decidido por el usuario (2026-12-02, L1): solo crear metas y registrar aportes. Quedan fuera de esta fase archivar, eliminar y editar una meta.
- **S4** Reglas del proyecto (`AGENTS.md`): cada monto guarda su moneda y la tasa vigente al registrarlo; el historial nunca se recalcula; nunca `double` para dinero; la UI lee solo desde Drift.
- **S5** Contrato de la API (`ahorra-api`, `src/app/goals/`): meta con `name`, `target_usd`, `target_date` (opcional) y `note` (opcional). Aporte con `kind`, `amount`, `currency` (`usd` o `ves`), `contributed_on`, `note` y las tasas BCV y USDT guardadas al registrarlo.
- **S6** Supuesto (a confirmar): en esta fase solo se registran aportes (`deposit`). Los retiros (`withdrawal`) de la API quedan fuera hasta que se pidan.
- **S7** Decisión (2026-12-02, L3): cada meta tiene un tipo `kind` con valor `savings` o `investment`, obligatorio al crearla. La pantalla Metas muestra dos secciones, una por tipo. Los dos tipos comparten modelo, aportes y sincronización. El cálculo de rendimiento de inversiones no entra en esta fase; solo aportes, como en ahorro.
- **S9** Cambio de contrato en `ahorra-api` (repo aparte): agregar `kind` a la meta, con valores `savings` o `investment`. Es un campo nuevo requerido al crear. Las metas existentes reciben `savings` (decisión del usuario, L4).
- **S8** Sincronización (`docs/areas/database.md`, ADR-011): metas y aportes siguen el mismo patrón que gastos. Se escriben primero en Drift y luego pasan por `core/sync`.

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| T0 | S9 | hecha (repo `ahorra-api`) | hecha: merge a `main` y deploy en el VPS, `kind` verificado en `https://ahorra-api.duckdns.org/openapi.json` | `7c3018d`, `add1d13` |
| T1 | S4, S5, S7, S8 | Antigravity | hecha (`flutter analyze` sin issues, 194 tests en verde) | `6156cff` |
| T2 | S4, S2, S7 | Antigravity | hecha (`flutter analyze` sin issues, 205 tests en verde) | `a64b5d1` |
| T3 | S2, S7 | Antigravity | hecha (`flutter analyze` sin issues, 218 tests en verde) | `997caa3` |
| T4 | S2, S3, S5 | Antigravity | hecha (`flutter analyze` sin issues, 229 tests en verde) | `6e7bc98` |
| T5 | S2, S3, S4, S6 | Antigravity | hecha (`flutter analyze` sin issues, 240 tests en verde) | `7f981af` |

T1 tablas Drift `goals` y `goal_contributions`, con handlers de sincronización. T2 cálculo de progreso en `domain/`, puro Dart. T3 lista de metas con estado vacío y tarjetas de progreso. T4 formulario para crear una meta. T5 hoja para registrar un aporte en USD o Bs, con la tasa vigente guardada.

## Log

- **L1** (2026-12-02) Usuario: "pasemos al apartado de metas y compras" y luego "Solo crear y aportes (Recomendado)". Alcance: crear metas y registrar aportes; archivar, eliminar y editar quedan fuera.
- **L2** (2026-12-02) Usuario: "ok esto es por si hay un apartado que sea especifico para ahorrar y otro que sea especifico para invertir, no son los mismos conceptos". Se reescribe S7 como pregunta abierta.
- **L3** (2026-12-02) Usuario: "ok entiendo hagamoslo de esta manera entonces", tras la recomendación de un campo de tipo con dos secciones (una meta por tipo, mismo modelo). Se fija S7 y se agregan S9 y la tarea T0 en `ahorra-api`. Pendiente: definir el valor por defecto de las metas existentes antes de migrar.
- **L4** (2026-12-02) Usuario: "son savings". Las metas existentes reciben `savings` en la migración (S9).
- **L5** (2026-12-02) Revisión de T0 (`7c3018d`): pytest 348 en verde, ruff y mypy sin problemas, migración correcta, por Claude. Hallazgo: la migración no cambia `updated_at`, así que el sync incremental no envía `kind` a metas ya sincronizadas. Usuario: "Sí, actualízalo". Se prepara T0b en `odd/prompts/T0b-goal-kind-sync-bump.md`; Antigravity lo implementa.
