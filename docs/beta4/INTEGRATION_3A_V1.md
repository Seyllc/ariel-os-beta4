# Contrato 3A v1 para consumo posterior por 3AB

**Ámbito:** Foundation + Identity, PostgreSQL 17 local, un propietario, actores sintéticos. Interfaz SQL v1 implementada en `sql/001_foundation.sql`–`003_identity_effects.sql`. Este contrato no implementa ni autoriza 3AB. El propietario revisa la PR #10; 3AB requiere después 3A integrado y autorización independiente.

## 1. Transporte, autenticación y bootstrap

Las operaciones son funciones SQL tipadas; devuelven JSONB salvo `grant_capability` (UUID). Las respuestas Identity y evaluate incluyen `contract_version: 1`. No son RPC Supabase ni HTTP. No se probó Supabase Auth, JWT, PostgREST/Data API, RLS con `auth.uid()` ni integración real entre agentes.

El actor se deriva de **session_user**, establecido por una conexión PostgreSQL autenticada, y del registro privado `foundation_private.actors`. No aceptar actor/owner/policy efectiva desde metadatos del cliente, GUC, nombres de referentes ni SET ROLE. El laboratorio verifica SCRAM en **todas** las reglas HBA y rechaza contraseñas incorrectas. En pruebas, el administrador de la base desechable registra un propietario y tres agentes; las contraseñas se generan en memoria. No existe enrolamiento público, federación ni persistencia de credenciales.

`b4_store` posee tablas/esquemas; `b4_exec` posee funciones y tiene permisos mínimos de tablas; ambos NOLOGIN, sin superuser/BYPASSRLS. `b4_client` permite CONNECT y uso de APIs, sin DML ni lectura de tablas privadas. RLS es forzada. Las funciones de privilegio elevado tienen search_path fijo y EXECUTE no público. Solo el actor propietario registrado puede conceder/revocar políticas y decidir propuestas. PostgreSQL/Docker administrador pertenece a la base de confianza, no a la frontera de adversarios probada.

El runner solo crea bases en **contenedores nuevos** en un endpoint local Unix/named pipe; no acepta DSN ni un contenedor existente. SQL versionado se aplica en orden a `ariel_3a`. El bootstrap de pruebas no es un mecanismo de despliegue ni una autorización de uso con información real.

## 2. Contexto y capacidades

`scope_id` es un UUID opaco de ámbito de seguridad/contexto. En el fixture Work corresponde a un sitio+edificio, identificados por UUID; la jerarquía reside exclusivamente en Work. Identity conserva el ámbito de exposición, sin poseer relaciones padre/hijo ni trabajos. Los edificios sintéticos 701 y 706 comparten sitio y tienen capacidades independientes. Un referente canónico es dato; no es actor autenticado.

Una capacidad se concede para **actor + dominio + operación + scope + purpose + vigencia**. No hay comodines ni elevación por confianza. `create_unit` exige además la regla `explicit_attestation`. Una única política no revocada por esa combinación evita concesiones duplicadas que sobrevivan inadvertidamente a una revocación; cambiar vigencia/alcance requiere revocar y conceder otra política. La revocación incrementa versión.

| Operación de política | Uso |
| --- | --- |
| `identity/read` | Visibilidad del ámbito Identity |
| `work/context_read` | Lectura independiente del contexto Work sintético |
| `identity/propose` | Persistir intención/vínculo sintético autorizado |
| `identity/execute` | Ejecutar o recuperar recibo de un efecto local |
| `identity/create_unit` | B+ de creación, además de execute/read/context_read y evidencia verificada |
| `identity/correct_alias` | Corregir el alias del mismo referente |

Todas las llamadas Identity requieren read y context_read del mismo purpose/scope; cada mutación requiere también su operación. Una aprobación del propietario no reemplaza el permiso actual del agente para ejecutar. RLS aporta un filtro adicional por ámbito; las funciones comprueban operación/finalidad. El ámbito es la granularidad de visibilidad de este MVP; no implementa expedientes de dominios sensibles.

## 3. Firmas SQL públicas

Los argumentos se muestran en su orden real. UUIDs son datos opacos; `request_id` es distinto de `source_event_id`. No usar nombres de actor en llamadas Identity.

```text
foundation.evaluate(domain text, operation text, scope uuid, purpose text) -> jsonb
foundation.grant_capability(grantee name, domain text, operation text, scope uuid,
    purpose text, starts timestamptz, expires timestamptz,
    evidence text DEFAULT NULL) -> uuid                 [solo propietario]
foundation.revoke_capability(policy uuid) -> jsonb      [solo propietario]

identity.resolve(reference text, scope uuid, purpose text,
    kind text DEFAULT 'unit') -> jsonb
identity.propose(reference text, scope uuid, purpose text,
    source_event uuid, evidence text, request uuid) -> jsonb
identity.get_proposal(proposal uuid, scope uuid, purpose text) -> jsonb

foundation.confirm_identity(proposal uuid, scope uuid, purpose text,
    expected_version integer, request uuid, approve boolean,
    expires timestamptz) -> jsonb                      [solo propietario]
foundation.revoke_decision(decision uuid) -> jsonb      [solo propietario]
identity.confirm_or_execute(proposal uuid, scope uuid, purpose text,
    expected_version integer, request uuid,
    decision uuid DEFAULT NULL) -> jsonb
identity.correct_alias(alias uuid, scope uuid, purpose text, spelling text,
    expected_version integer, source uuid, request uuid) -> jsonb

work_fixture.read_context(scope uuid, purpose text) -> jsonb
```

Los textos de referencia están limitados a 120 caracteres. Normalización: trim, espacios consecutivos a uno y minúsculas. No realiza fuzzy matching, transliteración ni equivalencia semántica. Un alias puede repetirse entre entidades/contextos; la resolución devuelve incertidumbre, no el candidato más parecido.

## 4. Respuestas, incertidumbre y estados locales

| Resultado | Significado |
| --- | --- |
| `RESOLVED` | Un ID canónico visible; incluye kind, identity_version, alias_id/alias_version, scope_id, work_context_version y work_registered |
| `AMBIGUOUS` | Más de un candidato visible; máximo 21 candidatos en esta interfaz mínima, sin escoger uno |
| `NO_REFERENCE` | Falta referencia/contexto suficiente; scope NULL solo busca candidatos ya visibles, sin crear nada |
| `UNKNOWN_UNIT_OF_KNOWN_BUILDING` | Contexto Work conocido y autorizado, sin identidad unit coincidente; permite proponer |
| `UNKNOWN_PROPERTY` | Sin referente del tipo no-unit solicitado en el contexto verificable; no afirma inexistencia global |
| `UNAVAILABLE_OR_RESTRICTED` | Respuesta neutra idéntica para ámbito/recurso no disponible y restringido; sin candidatos, conteos o motivos sensibles |
| `IDENTITY_PENDING` | Propuesta local o efecto que no puede ejecutarse todavía; NO es estado de evento |
| `IDENTITY_DENIED` | Efecto local denegado/sustituido; NO es rechazo semántico de evento |
| `IDENTITY_APPLIED` | Mutación local confirmada o replay de su recibo; NO significa Work APPLIED |

Propuestas: `OPEN → AUTHORIZED → APPLIED`, `OPEN → APPLIED` bajo B+ vigente, `OPEN → REJECTED` por propietario y `OPEN/AUTHORIZED → SUPERSEDED` por cambio de precondiciones Work. `AUTHORIZED` conserva cero altas hasta ejecutar. Un efecto aplicado conserva un recibo inmutable; posteriores llamadas pueden devolverlo, sin afirmar que las precondiciones Work originales sigan vigentes.

`get_proposal` devuelve estado/versión actual. `propose` devuelve recibo de la llamada: replay puede conservar el estado que tenía cuando se aceptó, por lo que no reemplaza get_proposal. `source_event_refs` solo expone los vínculos aportados por el actor actual, aunque la propuesta sea compartida. No hay API de catálogo general, lectura de fuentes sensibles o auditoría indiscriminada.

## 5. Confirmación, evidencia y revalidación

`confirm_identity` solo acepta la sesión autenticada del propietario. Registra una decisión de alcance exacto, cambia a AUTHORIZED/REJECTED e incrementa versión; no crea entidad. Su expiración debe estar en el futuro y dentro de 24 horas. Ese límite es una elección física propuesta para el laboratorio. Un retry debe conservar **todos** los argumentos, incluida la fecha absoluta de expiración.

Para ejecutar con aprobación, presentar el `decision_ref` devuelto y la nueva versión de propuesta. El servidor valida que la decisión exista en Foundation, corresponda a la misma propuesta/versión/ámbito/finalidad, esté aprobada, no revocada y no caducada. Presentar un UUID o afirmar `owner=true` no acredita aprobación. Sin decision_ref, solo una política B+ específica permite el efecto; falta de autorización mantiene pendiente.

**La clasificación de evidencia del cliente no basta.** Para crear una identidad se exige una fuente de tipo `explicit_attestation` vinculada a la propuesta **y** una coincidencia en el oráculo sintético `work_fixture.attestations` por source_ref, scope y referente normalizado. Solo el administrador del fixture lo carga; agentes y ejecutor tienen únicamente SELECT. Referencias falsas, correspondientes a otro objetivo o retiradas no autorizan efectos, aun con política B+.

Este oráculo contiene solo referencias UUID y precondiciones sintéticas; no captura eventos, payloads ni fuentes reales. No verifica el mundo físico. 3AB deberá integrar, bajo su propia autoridad/contrato, evidencia de sus entradas sintéticas capturadas: no copiar una etiqueta libre del cliente para fingir procedencia. Reemplazar este adaptador por uno real queda fuera de 3A.

Una creación de Identity no escribe Work ni certifica que una unidad física exista. `work_registered` solo vale como observación de la versión Work incluida y compara el ID, no solo el alias. El consumidor debe consultar su propia autoridad Work antes de cualquier efecto de dominio.

## 6. Idempotencia y concurrencia demostradas

- Clave de intención create: JSONB `[1, "identity", scope, purpose, "create_unit", referencia_normalizada, versión_Work]`. Excluye request y fuente individual. Review añade referentes de origen/destino cuando son inequívocos; nunca escoge un homónimo arbitrario.
- Clave de llamada: `(session_user, operation, request_id)`, con comparación de argumentos. Repetición exacta retorna el recibo; cambiar argumentos bajo la misma clave da `REQUEST_CONFLICT` sin efecto.
- Clave de vínculo: `(proposal_id, source_event_id)`. Dos fuentes distintas comparten una intención y conservan dos vínculos; repetir una fuente no la duplica ni sustituye su evidencia.
- Todas las APIs toman el lock transaccional `347031` y exigen READ COMMITTED. También los cambios administrativos del fixture toman ese lock. No se aceptan snapshots Repeatable Read/Serializable que puedan conservar permisos obsoletos. La vigencia usa reloj actual, no inicio de transacción.
- El orden es el del lock y commit: si la revocación confirma antes de la nueva operación, no se permite el efecto; si la ejecución obtiene el lock primero, puede confirmar antes de revocación. Revocar no deshace efectos anteriores. Los tests observan ambos órdenes con sesiones concurrentes y locks reales.
- Entidad, alias, estado de propuesta, recibo, request y auditoría de efecto se confirman juntos. Un fallo SQL revierte ese conjunto, demostrado por inyección antes de guardar alias. No se afirma atomicidad con Work ni recuperación de eventos.
- Los replays vuelven a verificar permisos actuales de lectura/ejecución antes de devolver recibos. Recuperar un efecto histórico no reejecuta ni renueva su antigua decisión.

El lock global favorece simplicidad y corrección de este MVP; reduce el paralelismo. Usar transacciones cortas. Los tests ponen timeouts de sesión, pero un cliente SQL privilegiado para conectar puede intentar agotamiento de recursos: no se declara protección DoS ni aptitud de exposición pública. Los clientes no poseen tablas/roles ejecutores; el administrador de PostgreSQL/Docker sigue siendo confiable.

## 7. Corrección y errores

Una corrección de grafía conserva entity_id, añade historia del alias e incrementa versiones. Se admite normalización del mismo texto o una corrección que el fixture Work vincula al mismo ID. Un nuevo nombre que identifica otro referente, es ambiguo o no puede verificarse abre `review_reference` (con permiso de propuesta), **no ejecutable en este MVP**. Fusión, redirección y reatribución de trabajos están fuera de alcance.

Errores SQL de credenciales/permisos, argumentos inválidos, aislamiento no soportado y fallos técnicos se propagan como errores; nunca se inventa un resultado semántico de evento. `STALE_VERSION` exige releer; `PRECONDITION_CHANGED` supersede la propuesta y exige nueva resolución/propuesta. No repetir un cambio bajo la misma clave con argumentos distintos. `INSUFFICIENT_EVIDENCE` y `NO_AUTHORIZATION` mantienen espera local; el silencio no concede autorización.

## 8. Responsabilidades reservadas a 3AB y reproducción

3AB deberá poseer captura durable, estados/resultados de **evento**, su idempotencia, replanificación, recibo independiente Work, reintentos, watchdog e incidentes; ninguno está presente aquí. No tomar IDENTITY_APPLIED ni una propuesta AUTHORIZED como aplicación del evento. Debe conservar correlación con proposal_id/source_event_id y revalidar permisos, versión y autoridad antes del efecto propio.

Pruebas completas en un laboratorio nuevo: `python scripts/run_3a.py --stage all --report work/verification.json`. Requiere Python 3.12 probado, Docker local operativo y la imagen oficial del digest indicado en IMPLEMENTATION_3A. Opcionales `--docker <ruta>` y `--context <contexto-local>`. El runner no modifica otros contenedores ni bases. Se detiene y elimina su contenedor en finally, también ante aserción fallida; verifica su ausencia. No dejar una instancia persistente como producto de 3A.

T2C-04/05/10/11/12 permanecen **PARTIAL respecto del contrato original**, aunque sus aserciones Identity pasen. T2C-16/17 y T3AB, T2C-18/19, Supabase Auth/JWT/Data API, carga/rendimiento de producción y fuentes reales: **NOT RUN**. No implementar retención de datos reales en este laboratorio desechable; necesitará contrato posterior antes de usar tales datos.
