# Fase 3 (1/3): desbloqueo local con PIN y huella

Objetivo: bloquear la app al volver de segundo plano con PIN de 4 dígitos o huella, sin cambiar la sesión del servidor. Rama: `master` (la rama `feat/expenses` se borró; ahora `feat/<tema>` desde `master`). Estrategia: `ask-on-risk`. Tests: `flutter test`, `flutter analyze`.

## Specs

- **S1** Roadmap: "pantalla de desbloqueo local (PIN/biometría)".
- **S2** Diseño aprobado (`docs/areas/design.md`, "Desbloqueo"): indicador de PIN de 4, teclado 3×4 con huella y borrar, salida "Ingresar con usuario y contraseña". Captura: `docs/areas/screens/desbloqueo.png`. Copy de UI en inglés según `AGENTS.md`; el diseño trae copy en español, así que se traduce.
- **S3** `docs/areas/frontend.md`: "Pantalla de desbloqueo local (PIN / biometría): fuera de Fase 1; pendiente para fase posterior."
- **S4** Reglas del proyecto (`AGENTS.md`): "Single user: login only, no sign-up screen." Las credenciales y tokens ya viven en almacenamiento seguro (`flutter_secure_storage`).
- **S5** Supuesto (a confirmar): el PIN se guarda con hash y sal en almacenamiento seguro; nunca en texto plano ni en Drift.
- **S6** Supuesto (a confirmar): la app se bloquea al volver de segundo plano después de un tiempo configurable; por defecto, inmediato.
- **S7** Supuesto (a confirmar): la huella usa `local_auth`, que es una dependencia nueva. Requiere aprobación antes de agregarla.
- **S8** Supuesto (aprobado el 2026-11-30, reemplazado por S12 a S15 en L11): el PIN se borraba al cerrar sesión. Ya no aplica.
- **S12** Decisión del usuario (2026-12-01, L11, opción A): si hay sesión guardada y PIN, al abrir la app se pide el PIN y no el correo. Los tokens se mantienen mientras no se cierre sesión.
- **S13** Decisión (opción A): el botón "Ingresar con usuario y contraseña" de la pantalla de desbloqueo lleva al login sin borrar el PIN ni los tokens. Tras un login correcto, el PIN existente se conserva.
- **S14** Decisión (opción A, interpretada como se propuso): "Cerrar sesión" en Configuración borra tokens y PIN. Es la única salida que borra el PIN.
- **S15** Confirmado por el usuario (2026-12-01, L12): tras 5 PIN incorrectos seguidos, la app pide correo y contraseña en lugar del PIN, sin borrar el PIN guardado.
- **S9** Requisito del usuario (2026-12-01, L8): "la verdad creo que lo mejor es ambas, si el usuario no quiere crear el pin entonces que este la opcion tambien". Tras el primer login exitoso se pide crear el PIN de 4 dígitos, con la opción de omitirlo. Si lo omite, la app no se bloquea.
- **S11** Corrección (2026-12-01, L10): desde Configuración, la pantalla de crear o cambiar PIN no muestra "Skip for now" y tiene un botón de volver que regresa a Configuración. Solo el paso posterior al login ofrece omitir.
- **S10** Requisito del usuario (2026-12-01, L8): la misma opción de crear el PIN existe en una pantalla de configuración, para quien lo omitió antes. Mientras no haya PIN, esa opción aparece como "Crear PIN"; con PIN, aparece como "Cambiar PIN".

## Tasks

| ID | Specs | Ruta | Estado | Commit |
|---|---|---|---|---|
| T1 | S4, S5 | Antigravity | hecha, revisada por Claude (analyze y tests en verde) | `fa8d7cf` |
| T2 | S1, S2, S5, S6 | Antigravity | hecha, revisada por Claude (analyze y tests en verde) | `34b5c8a` |
| T3 | S7 | Antigravity | hecha, revisada por Claude (analyze y tests en verde); huella probada en el teléfono por el usuario: aprobada | `015c651` |
| T4 | S9, S10 | Antigravity | hecha, revisada por Claude (analyze y tests en verde); su corrección quedó incluida en T5 (L10) | `20b8d69` |
| T5 | S11 | Antigravity | hecha, revisada por Claude (analyze sin issues y 177 tests en verde); probada en el teléfono por el usuario: todo bien | `1394912` |
| T6 | S12, S13, S14, S15 | Antigravity | hecha, revisada por Claude (analyze y tests en verde) | `b205422` |
| T7 | S14 | Antigravity | hecha, revisada por Claude (analyze sin issues y 171 tests en verde); se quitó el menú de cuenta de Home | `1e71f4d` |
| — | S8 | resuelta por S14: el cierre de sesión en Configuración borra tokens y PIN (confirmado en L15) | cerrada | — |

## Log

- **L1** (2026-11-30) Pedido: "pasemos a armar la siguiente fase entonces" y "sí, confirmo el orden y la división en tres". Fase 3 en tres entregables; este es el primero: desbloqueo, después metas y después compras.
- **L2** Supuestos S5 a S8 pendientes de confirmar por el usuario antes de implementar.
- **L3** (2026-11-30) Usuario: "Sí, apruebo". Quedan aprobados S5 a S8, incluida la dependencia `local_auth` (S7). T1 pasa a Antigravity con prompt en `odd/prompts/T1-pin-storage.md`.
- **L4** (2026-11-30) Dependencia `cryptography` ^2.9.0 aprobada por el usuario; entró en el commit de T1 (`fa8d7cf`) y no en un commit aparte. Revisión de T1: analyze sin issues y 130 tests en verde, corridos por Claude. PBKDF2-HMAC-SHA256, 100.000 iteraciones, sal aleatoria de 16 bytes y comparación en tiempo constante. El PIN se guarda en almacenamiento seguro dentro de `features/auth/`, por decisión de Antigravity, que no contradice `AGENTS.md`. La tarea #89 de FunWork la creó Antigravity; no la pude verificar desde esta sesión.
- **L5** (2026-11-30) Revisión de T2 (`34b5c8a`): analyze sin issues y 142 tests en verde, corridos por Claude. Bloqueo tras segundo plano con timeout por defecto cero, redirección a `/unlock` y salida al login. La huella queda para T3 porque `local_auth` aún no está en `pubspec.yaml`. Antigravity también creó la tarea #90 de FunWork, sin verificar desde aquí.
- **L8** (2026-12-01) Hallazgo: en el teléfono no hay ninguna pantalla para crear el PIN. T1 a T3 no especificaron la creación del PIN, así que no existe. Usuario: "la verdad creo que lo mejor es ambas, si el usuario no quiere crear el pin entonces que este la opcion tambien". Se agregan S9 y S10 y la tarea T4.
- **L13** (2026-12-01) Revisión de T6 (`b205422`): analyze sin issues y 171 tests en verde, corridos por Claude. Constante `maxWrongPinAttempts = 5` en `lock_rules.dart`. Hallazgo: el menú "Sign out" de Home (heredado de Fase 1) sigue llamando a `signOut()`, que borra el PIN. S14 dice que la única salida que borra el PIN es Configuración, así que hay que retirar o cambiar ese menú.
- **L14** (2026-12-01) Revisión de T7 (`1e71f4d`): analyze sin issues y 171 tests en verde, corridos por Claude. El menú de cuenta de Home tenía solo "Sign out", así que se retiró completo (botón, `onSignOut` y cableado en el router). Home conserva solo el botón de Configuración. Configuración sigue siendo la única salida que borra tokens y PIN (S14). Revisado: no quedan referencias a "Sign out" en `lib/`; los `signOut()` restantes son el de Configuración y los tests.
- **L12** (2026-12-01) Usuario: "sí, confirmo S14 y S15". Ambos quedan confirmados.
- **L11** (2026-12-01) Usuario: "pense que el pin iba a ser otra opcion para no iniciar sesion siempre sino simplemente usar el pin en lugar de iniciar con el correo". Se analizaron tres opciones; el usuario eligió "opción A": el PIN desbloquea la sesión guardada. Supersede S8 y agrega S12 a S15. Pendiente de confirmar: S15 (5 intentos) y que el logout de Configuración borre también el PIN (S14).
- **L10** (2026-12-01) Prueba en el teléfono con el APK de T4. (a) El PIN aparece otra vez después de iniciar sesión aunque ya exista: el logout borra el PIN (T1, supuesto S8 aprobado), así que el flujo es el esperado si hubo logout antes; falta confirmar con el usuario si quería que el PIN sobreviva al logout. (b) Desde Configuración, "Create PIN" muestra "Skip for now"; es un error de T4 corregido en S11 y en la tarea T5.
- **L9** (2026-12-01) Revisión de T4 (`20b8d69`): analyze sin issues y 164 tests en verde, corridos por Claude. Crear PIN después del primer login con "Skip for now", y la opción "Create PIN" / "Change PIN" en `/settings`, enlazada desde un botón en Home. Pendiente: reconstruir el APK y probar el flujo completo en el teléfono.
- **L7** (2026-12-01) Build de Android verificado por Claude: `flutter build apk --debug` terminó con exit 0 y generó `build/app/outputs/flutter-apk/app-debug.apk` (166 MB). Sigue pendiente la prueba de la huella en un dispositivo real.
- **L6** (2026-11-30) Revisión de T3 (`015c651`): analyze sin issues y 154 tests en verde, corridos por Claude. `local_auth` ^3.0.2 aprobado; `MainActivity` pasa a `FlutterFragmentActivity` y se agrega `USE_BIOMETRIC`. El test de arquitectura se reformateó y agrega tres prefijos prohibidos en `domain/`; no se debilitó ninguna regla. Pendiente: el build de Android no se verificó (Antigravity reportó un bloqueo de `assembleDebug`, probablemente licencias del SDK sin aceptar) y la huella no se probó en hardware real. Hay que correr `flutter doctor --android-licenses` y `flutter build apk --debug` antes de cerrar la fase.
- **L15** (2026-12-30) Usuario: "Sí, confirmo que el cierre de sesión borre el PIN". Queda confirmado S14 también para el PIN: el cierre de sesión en Configuración borra tokens y PIN. Cierra la decisión abierta de S8 (L10). Pendiente solo la prueba de huella (#108 la marca como no probada).
- **L16** (2026-12-30) Usuario: "marcala como aprobada". Se marca como aprobada la prueba de huella de T3 (S7). Queda cerrada la prueba pendiente de la #108.
