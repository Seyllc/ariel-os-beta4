# Tramo 3AB — contrato de implementación sintética (BORRADOR / NOT RUN)

**Base:** `main` después de fusionar PR #10, commit `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50`. **Rama:** `impl/tramo-3ab-event-lifecycle-20261117`. Autorización del propietario: escribir código de 3AB ahora; **posponer las pruebas en PostgreSQL 17 aislado** hasta el próximo tramo de uso. Esta autorización no valida el código, no permite merge, Beta 3, producción ni 3B.

## Alcance implementado (código no ejecutado)

- `sql/004_event_foundation.sql`: extiende Foundation con capacidades Work **específicas**, sin otorgarlas automáticamente: `event_read`, `event_ingest`, `event_process`, `event_apply`, `event_recover`, `unit_register`. Crea eventos, envíos, solicitudes idempotentes, incidentes, efectos Work sintéticos y fallos inyectables. RLS forzada; clientes sin DML sobre las tablas privadas.
- `sql/005_event_intake.sql`: recepción transaccional `RECEIVED`, procedencia con fuente **declarada** (no verificada), deduplicación por `(scope_id, source_ref)`, lectura contextual y reclamación `PROCESSING` con lease.
- `sql/006_event_processing.sql`: vinculación con `identity.resolve/propose/confirm_or_execute` de 3A; espera reanudable, aplicación simulada en Work, recibos separados, reintentos técnicos, incidentes, watchdog manual y reapertura autorizada.

**No se ha ejecutado ninguna migración, función ni escenario.** Todos los resultados 3AB son **NOT RUN**. Los 23 PASS/5 PARTIAL publicados para `ef1afb8` corresponden a una versión anterior de 3A; **B4-D13 fusionado después sigue NOT RUN**. La PR de 3AB debe permanecer abierta y sin merge.

## Contratos públicos propuestos

Todas las llamadas requieren actor PostgreSQL autenticado por `session_user` y permisos exactos del ámbito `scope_id` y finalidad `purpose`. Además, requieren `identity/read` y `work/context_read` para consultar Identity. Los permisos Work de evento no sustituyen autorización de identidad ni de dominio.

| Función | Permiso Work principal | Resultado |
| --- | --- | --- |
| `event_runtime.ingest(scope, purpose, source_ref, reference, event_kind, request)` | `event_ingest` + `event_read` | Evento durable o respuesta neutra; recibo válido al confirmar transacción |
| `event_runtime.get_event(event, scope, purpose)` | `event_read` | Vista mínima autorizada y estado |
| `event_runtime.claim(event, scope, purpose, request, lease_seconds DEFAULT 300)` | `event_process` + `event_read` | `claim_token` temporal; no es un permiso |
| `event_runtime.complete(event, scope, purpose, claim_token, request, decision_ref DEFAULT NULL)` | `event_process`, `event_apply`, `event_read` | Revalida Identity y Work; espera, efecto o fallo técnico |
| `event_runtime.watchdog(scope, purpose, grace_seconds DEFAULT 0, limit DEFAULT 50)` | `event_recover` + `event_read` | Detecta claims abandonados por scope, reintenta o registra incidente |
| `event_runtime.reopen_incident(event, scope, purpose, request)` | `event_recover` + `event_read` | Reabre incidente autorizado preservando historial |

`source_ref` es una referencia aportada por el cliente sintético, guardada con `source_kind=synthetic_claim`: **no es evidencia externa autenticada**. Los tipos permitidos son `unit_observation` y `invalid_synthetic`. No se aceptan payloads arbitrarios ni escrituras a Work real.

## Flujo y autoridad

1. Recibir evento de unidad **bajo contexto conocido y autorizado**. Si no hay ámbito comprobable, devolver respuesta neutra y no inventar recepción ni asignar a otra unidad.
2. Reclamarlo mediante token de lease con actor autenticado; un token caducado/ajeno no autoriza mutar.
3. Resolver con Identity 3A. Una unidad desconocida bajo edificio confirmado abre **una propuesta compartida** con `source_event_id` propio y coloca el evento en `WAITING / AWAITING_CONFIRMATION`. No se crea identidad o trabajo por inferencia.
4. Tras la decisión del propietario, el consumidor autorizado puede pasar el `decision_ref` al completar un reclamo nuevo. **Solo Identity 3A** decide si la confirmación es auténtica, vigente, de unidad exacta y ejecutable. El agente sigue necesitando permiso `identity/execute`.
5. Una identidad resuelta permite usar el adaptador Work sintético. Si la unidad no está registrada, el adaptador exige además permiso Work `unit_register`, una propuesta Identity `APPLIED` ligada al propio evento y versión Work compatible; nunca se sobrescribe una vinculación conflictiva.
6. Solo después se escribe un efecto Work sintético único y un recibo semántico `APPLIED`. El recibo de Identity, el de Work y el del evento son referencias **distintas**. `IDENTITY_APPLIED` no es `APPLIED` de evento.
7. `invalid_synthetic` produce `REJECTED` con motivo fijo del contrato. Un fallo técnico produce `RETRYING` o `INCIDENT` con **resultado semántico NULL**, nunca rechazo inventado. `AWAITING_CONFIRMATION` solo se produce si existe propuesta de identidad real.
8. Los eventos `PROCESSING` abandonados son detectables por watchdog manual con umbral parametrizable. No hay cron, scheduler ni workers automáticos de producción.

**Elecciones físicas propuestas, no aprobadas como política de producción:** lock global de 3A, leases de 30–900 s, máximo tres intentos por defecto y backoff de hasta 60 s. El administrador del fixture puede inyectar fallos sintéticos; ningún cliente puede hacerlo mediante las APIs de evento.

## Siguiente ronda: validación obligatoria

Primero reproducir B4-D13 desde `main`, después aplicar `001` a `006` **en PostgreSQL 17 nuevo, local y desechable**, exclusivamente con datos sintéticos. Preparar y ejecutar T2C-16/17 y T3AB-01–12 del brief, más RLS, carreras de claim/complete/revocación, aislamiento, denegación de API directa, permisos separados, reinicios y fallos antes del commit. Capturar comandos, código de salida, hashes y SHA probado.

**Prohibiciones:** no importar nada de Beta 3, no conectarse a Supabase real, no ejecutar `main` contra una base de datos, no publicar un PASS sin salida real, no fusionar ni iniciar 3B. Los posibles defectos de SQL o seguridad descubiertos en pruebas exigen corrección antes de cualquier aprobación.
