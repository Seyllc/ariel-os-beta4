# Profile — carril real (070, #129)

Estado: **PROPOSED — código y pruebas en rama; sin aplicar en alojado.** Materializa la decisión del propietario del 2026-12-11 (#129): primer piloto de Profile con todos los dominios de origen legítimos, conservando propósito, economía contextual, fronteras de autoridad y la prohibición de salida privada a terceros.

## Qué cambia

- **Carril por piloto.** `lane` acepta `synthetic` o `pilot:<id>` (`pilot:W6`). Un carril real solo está abierto si el piloto sigue abierto, cubre `profile` y no está suspendido (`profile.lane_open`). 070 amplía W6 con `profile` mediante `foundation.widen_pilot`.
- **Admisión de fuentes por el servidor.** `profile.admit_source(event_id, domain)`: exige dueño vinculado (067), evento de piloto real abierto, dominio dentro del piloto y que ese dominio haya producido el evento (columna `source_event_id`, `opened_by_event_id`, `event_id` o `input_event_id` en una tabla del dominio). Para `profile`, una captura directa que declare `domains: ["profile"]`. Clase derivada: `CANONICAL_REFERENCE` (producida por un dominio) o `NATURAL_OBSERVATION` (captura directa). Sensibilidad derivada: Personal, Health y Therapy `RESTRICTED`; el resto `NORMAL`. La etiqueta del agente no cuenta. Exige además la política del dueño `DISCOVERY/ACCESS` para esa fuente. Un evento se admite en un solo dominio (otro intento: 23505).
- **Escrituras.** `contribute` toma el carril de sus fuentes admitidas; fuentes de carriles distintos o no admitidas fallan. Si alguna fuente es `RESTRICTED`, la aportación queda `RESTRICTED` aunque el agente diga `NORMAL`. El control de aprendizaje real exige `ACCESS` y `LEARN` por cada fuente de cada aportación de la cadena, con la sensibilidad de la fuente y la de la aportación.
- **Facetas por contrato.** `profile.admit_facet(contribution_id, route_domain, purpose, guidance_kind, guidance)`: solo el autor; pasa el mismo control de aprendizaje. Ya no depende de un INSERT administrativo.
- **Recuperación.** `retrieval_permitted` usa la clase y sensibilidad admitidas de cada fuente y el estado del carril. `EXTERNAL_DRAFT` sigue cerrado y `COMMUNICATION` sigue excluyendo Personal/Therapy/Health (069).
- **Controles del dueño.** `excluded`, `record_control` y `decide_policy` siguen el carril del claim; `decide_policy` acepta `lane` y cualquier dominio de origen.
- **Suspensión.** `profile.suspend_lane(reason)` (cualquier agente verificado, por F4) cierra todos los carriles reales y retira entregas. Solo el dueño reabre: operación `resume_lane` del canal de propietario (también `suspend_lane`). No borra historia ni toca productores. Estado operativo fuera de B1, como el vínculo.
- **Alta del dueño.** `profile_runtime.enroll_owner(auth_subject)` y `profile_runtime.revoke_owner()`, sin grants: solo el operador administrativo. Verifica que el usuario de Supabase Auth exista y no sea anónimo, crea un principal nuevo y deja el vínculo reconciliado.
- **Lo que no cambia.** El carril sintético se comporta igual (pruebas 065–069 sin cambios salvo la lista de funciones llamables). Un evento citado por Profile no se cierra ni se reinterpreta (EU1 no observa Profile).

## Pruebas (PG16 local, 2026-12-11)

- `tests/profile/real_lane.sql` (PRF REAL LANE PASS): sin vínculo y sin política deniega; inyección de agente rechazada; admisión derivada (clase, carril, sensibilidad), duplicado, productor equivocado, evento sin cita, evento sintético; captura directa de Profile; mezcla con fuente no admitida; Personal `RESTRICTED` con política aparte y etiqueta elevada; faceta solo del autor; recuperación sin y con concesión `CONTEXT`; borrador externo cerrado; suspensión de lectura y escritura y reapertura; exclusión del dueño sobre claim real; evento productor intacto; revocación.
- Cadena limpia 001–070 con todas las pruebas del CI: 256 PASS, 0 errores. Regresión por etapas 064→070 con Profile en cada etapa: PASS. B1 con fixture: `B1 RESTORE PASS` (114 tablas) y `restored_delivery` PASS. Huella PAR-01 de la cadena limpia igual a la escalonada: F_code `e87dbc78…` (293), C `cd458df1…`, V `80dabedd…`, T `278546f3…`, K `749978f1…`, I `07299cb1…`, CONTRACTS `2f2b6c5e…`.
- NO VERIFICADO: PG17 (lo cubre CI), ensayo sobre copia restaurada de datos reales (se hace antes de aplicar), comportamiento de agentes reales.

## Permisos iniciales propuestos (los aprueba el dueño con su sesión)

Fuentes: Identity, Work, Office, Finance y Profile en `NORMAL`; Personal, Health y Therapy en `RESTRICTED`. Para que una etiqueta `RESTRICTED` puesta por un agente no bloquee, cada dominio recibe también la sensibilidad contraria.

| Propósito | Operaciones | Alcance propuesto |
|---|---|---|
| DISCOVERY (aprender) | RECOGNIZE, ACCESS, LEARN | todos los dominios y sensibilidades |
| CONTEXT (usar en una conversación) | RECOGNIZE, ACCESS, USE | todos |
| REFLECTION (terapia, revisión) | RECOGNIZE, ACCESS, USE | todos |
| COMMUNICATION (redactar a terceros) | ninguna al inicio | cerrado; se abre después si hace falta |

Clase por dominio: `CANONICAL_REFERENCE` para los siete dominios productores y `NATURAL_OBSERVATION` para Profile. Son 128 decisiones independientes y versionadas; ausencia = denegado.

## Activación (después de revisión y luz verde)

1. Ensayo de 070 sobre copia restaurada de los datos reales; respaldo B1 previo.
2. Aplicar `canonical_070_profile_real_lane` con PAR-01 antes/después.
3. El dueño crea su usuario en Supabase Auth (correo y contraseña propios; nunca pasan por un agente).
4. El operador ejecuta `profile_runtime.enroll_owner(<id del usuario>)`.
5. El dueño registra las decisiones de política con su sesión (cliente local pendiente).
6. Prueba en vivo y respaldo posterior.

Ante una anomalía: `profile.suspend_lane` primero; preservar capturas posteriores al respaldo; no restaurar destructivamente.
