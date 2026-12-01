# Fase 3 (1/3): desbloqueo local con PIN y huella

Objetivo: bloquear la app al volver de segundo plano con PIN de 4 dígitos o huella, sin cambiar la sesión del servidor. Rama: `feat/expenses` (hasta definir la de Fase 3). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`.

## Specs

- **S1** Roadmap: "pantalla de desbloqueo local (PIN/biometría)".
- **S2** Diseño aprobado (`docs/areas/design.md`, "Desbloqueo"): indicador de PIN de 4, teclado 3×4 con huella y borrar, salida "Ingresar con usuario y contraseña". Captura: `docs/areas/screens/desbloqueo.png`. Copy de UI en inglés según `AGENTS.md`; el diseño trae copy en español, así que se traduce.
- **S3** `docs/areas/frontend.md`: "Pantalla de desbloqueo local (PIN / biometría): fuera de Fase 1; pendiente para fase posterior."
- **S4** Reglas del proyecto (`AGENTS.md`): "Single user: login only, no sign-up screen." Las credenciales y tokens ya viven en almacenamiento seguro (`flutter_secure_storage`).
- **S5** Supuesto (a confirmar): el PIN se guarda con hash y sal en almacenamiento seguro; nunca en texto plano ni en Drift.
- **S6** Supuesto (a confirmar): la app se bloquea al volver de segundo plano después de un tiempo configurable; por defecto, inmediato.
- **S7** Supuesto (a confirmar): la huella usa `local_auth`, que es una dependencia nueva. Requiere aprobación antes de agregarla.
- **S8** Supuesto (a confirmar): si falla la huella tres veces o se olvida el PIN, la salida es el login con usuario y contraseña; el PIN se borra al cerrar sesión.

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| T1 | S4, S5 | Antigravity | prompt entregado (`odd/prompts/T1-pin-storage.md`) | — |
| T2 | S1, S2, S5, S6 | pendiente | pendiente | — |
| T3 | S7 | pendiente (requiere aprobación de la dependencia) | pendiente | — |
| T4 | S8 | pendiente | pendiente | — |

## Log

- **L1** (2026-11-30) Pedido: "pasemos a armar la siguiente fase entonces" y "sí, confirmo el orden y la división en tres". Fase 3 en tres entregables; este es el primero: desbloqueo, después metas y después compras.
- **L2** Supuestos S5 a S8 pendientes de confirmar por el usuario antes de implementar.
- **L3** (2026-11-30) Usuario: "Sí, apruebo". Quedan aprobados S5 a S8, incluida la dependencia `local_auth` (S7). T1 pasa a Antigravity con prompt en `odd/prompts/T1-pin-storage.md`.
