# Plantillas de compra por tienda. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`) (app) y rama nueva desde `main` en `ahorra-api`. Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`, `pytest`. Keystone: por crear.

## Specs

- **S1** Una lista puede ser **plantilla** (de una tienda o tipo de compra, por ejemplo "Carnicería Tal" o "Maní"). Una plantilla nunca se cierra y siempre es editable: agregar, quitar y cambiar cantidades.
- **S2** Desde una plantilla se crea una **compra nueva**: una lista abierta, no plantilla, con copia de los productos y cantidades de la plantilla, todos en pendiente. La compra se hace sobre esa copia.
- **S3** Terminar la compra cierra la **copia**, igual que hoy (S6 de `fase3-compras.md`). La plantilla no cambia. Cada compra tiene su propio ID de gasto, porque la copia tiene su propio ID de lista.
- **S4** Las plantillas no aparecen como listas abiertas de compra en la pestaña, sino en su propia sección. Las compras cerradas siguen como historial.
- **S5** Contrato de la API: las listas tienen un campo `is_template` (booleano, por defecto `false`). Las listas existentes quedan como `false`. Sin ese campo la app no puede distinguir plantillas.
- **S6** Precios: en esta fase el precio sigue siendo el último precio del producto, igual que hoy. El precio por tienda queda para una fase posterior (opción C).
- **S7** Riesgo: cambia el contrato de listas y la sincronización. Verificación independiente antes de cerrar la tarea de API.
- **S8** La API rechaza cerrar una plantilla: `POST /shopping/lists/{list_id}/close` sobre una lista con `is_template = true` responde `409` y la lista queda abierta. Cerrar una compra normal no cambia. La regla vive en la API porque la app es offline-first y una plantilla cerrada sin conexión llegaría a la API al sincronizar.

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| P1 | S5 | Antigravity (`ahorra-api`), prompt `odd/prompts/T13-api-list-template-flag.md` | hecha | `1155347` |
| P2 | S1, S2, S3, S4 | Antigravity (`rinde`), prompt `odd/prompts/T14-app-list-templates.md` | hecha, aceptada por el usuario en el teléfono (Keystone #171 Done) | `b6f1e40` |
| P3 | S8 | Antigravity (`ahorra-api`), prompt `odd/prompts/T15-api-template-close-guard.md`, sobre `feat/shopping-list-template` | hecha | `02d0505` |

## Log

- **L1** (2026-12-21) Usuario: "creo que es mejor que replanteamos esto ya que me gustaria tener las listas guardadas de los supermercados... Vamos con la opción B". Problema: al cerrar la compra, la lista desaparece y no se puede reusar. Se eligió la opción B (plantilla + copia al comprar).
- **L2** (2026-12-21) Decisión de diseño: la copia se crea al **empezar** la compra, no al terminar. Así la plantilla nunca se toca y el cierre de la copia no cambia (S3).
- **L3** (2026-12-21) La verificación independiente de P1 (commit `1155347`) pasó S5 y S7. Quedó una brecha: la API cierra plantillas si se llama directamente. Usuario eligió la opción A: bloquear en la API (S8, P3).
