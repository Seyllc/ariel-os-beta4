# Implementación 3A — registro incremental


> **Corrección de estado, 2026-11-19 [VERIFIED GitHub]:** PR #10 fue **fusionada en main** el 17-nov-2026 (commit c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50). Las referencias históricas inferiores a «pendiente de merge» corresponden al momento previo, no al estado actual. B4-D13 quedó aprobada funcionalmente como dos rutas, incluida confirmación owner_reported; su código añadido tras ef1afb8 **no se probó en PostgreSQL**. Los 23 PASS / 5 PARTIAL históricos solo cubren ef1afb8, no B4-D13 ni 3AB. Este documento sigue siendo historia de implementación local, **no certificación Supabase**. El diseño físico candidato E2E está en [E2E_SUPABASE_TARGET](E2E_SUPABASE_TARGET.md).


**Estado:** M1–M4 entregados para revisión; PR #10, misma rama `impl/tramo-3a-foundation-identity`.
Las elecciones físicas de este documento son propuestas de implementación para revisión; no nuevas decisiones atribuidas al propietario. Solo PostgreSQL local sintético. No 3AB/3B.

## Preflight reanudado — 2026-11-17

El propietario reportó Docker operativo. Codex comprobó por separado Docker Desktop 4.99.0, Engine/CLI 29.9.3, contexto `desktop-linux`, endpoint local `npipe:////./pipe/dockerDesktopLinuxEngine`. El CLI existe en `%LOCALAPPDATA%/Programs/DockerDesktop/resources/bin/docker.exe`, aunque el PATH heredado de esta sesión no lo incluye.

Se inició un contenedor **nuevo**, red `none`, sin puertos publicados, PGDATA en tmpfs de 256 MiB, sin montajes persistentes y `--rm`. Se conectó por SQL a `ariel_3a`, comprobó PostgreSQL **17.12**, creó una tabla sintética, insertó una fila y verificó `count(*)=1`. Después se detuvo y comprobó que desapareció. Imagen oficial fijada: `postgres@sha256:0d938e975177bef9f1f61f3f9dbcf2e0aa0a139568f66d3415ed8892eb97f6ac` (Linux amd64). El bloqueo previo queda resuelto; su evidencia histórica se conserva.

## M1 Foundation

`sql/001_foundation.sql`: actores de servidor separados de referentes, capacidades explícitas por actor/dominio/operación/contexto/finalidad/vigencia, versión y revocación; auditoría mínima. Solo una sesión PostgreSQL autenticada como actor propietario puede conceder/revocar. Las pruebas usan sesiones TCP SCRAM con contraseñas efímeras generadas en memoria; no confían en `SET ROLE`, `owner=true`, un actor enviado por cliente ni GUC/JWT del cliente.

Roles sin login separados para propiedad de tablas y ejecución de funciones, sin superuser ni BYPASSRLS. Tablas privadas, RLS forzada y permisos mínimos; funciones SECURITY DEFINER con search_path fijo, referencias calificadas y EXECUTE revocado de PUBLIC por defecto. La identidad efectiva se toma de `session_user`.

Elección deliberadamente simple: un lock transaccional serializa APIs y revocaciones de este MVP de un propietario. READ COMMITTED obligatorio; snapshots antiguos se rechazan. El lock se retiene hasta commit/rollback, por lo que revocar primero impide el efecto posterior y un efecto que gana el lock puede confirmar antes de la revocación. El costo es menor concurrencia; no se promete rendimiento de producción ni protección completa contra denegación de servicio de un cliente SQL malicioso.

Reproducción: `python scripts/run_3a.py --stage m1 --report work/m1-report.json`. El runner verifica endpoint local, crea siempre una base/contenedor nuevos, usa credenciales efímeras, conecta por loopback dentro del contenedor sin publicar puertos y limpia incluso tras fallos. No acepta una URL de una base existente. Resultados: `M1-context-revocation`, `M1-authentication-boundary`, `M1-validity` ejecutados correctamente; no acreditan todavía la matriz Identity ni carreras entre confirmación y efecto.

## M2 Identity

`sql/002_identity.sql`: referentes y alias contextualizados, resolución con homónimos, ausencia/insuficiencia y opacidad; propuestas compartidas con clave de intención que incluye ámbito, finalidad y versión Work, sin incluir evento ni request; vínculos sintéticos separados e idempotencia de llamada por actor/operación/request. Una clave reutilizada con otro payload se rechaza. Los alias no son globalmente únicos. Tablas privadas con RLS forzada y controles de propósito/operación en las funciones.

El adaptador `work_fixture.read_context` solo lee estructura sintética de otra autoridad. Las APIs Identity no tienen permisos de escritura sobre ella. El fixture administrativo incrementa versión y toma el mismo lock para simular cambios de precondición. Resolver una entidad no significa que Work la haya registrado; `work_registered` compara el ID canónico referenciado por Work, no solo el texto del alias.

Comando: `python scripts/run_3a.py --stage m2 --report docs/beta4/evidence/3a-m2.json`. Pruebas ejecutadas: T2C-01/02/03/13/14, propuesta concurrente compartida y replay/conflicto de request; T2C-04/05 **PARTIAL**, solo estado local y referencias sintéticas. Se corrigió una ambigüedad entre variable PL/pgSQL y alias de tabla detectada por la primera ejecución T2C-01; la prueba se volvió a ejecutar. No atribuir a M2 los efectos ni las carreras de revocación pendientes de M3.

## M3 Efectos locales y seguridad

`sql/003_identity_effects.sql`: Foundation registra confirmaciones auténticas del propietario y permite revocarlas. Identity conserva AUTHORIZED sin crear entidad; la ejecución revalida permisos actuales, decisión/política y versión Work. Recibos IDENTITY_APPLIED son locales; Work no se modifica. Dedupe y receipt/request/alias/entidad se confirman en una transacción. Correcciones ortográficas conservan ID/historia; cambio hacia otro referente abre una propuesta de revisión que este MVP no puede ejecutar.

La primera suite M3 detectó un fallo del laboratorio: initdb había permitido `trust` para loopback, así que una contraseña incorrecta no era rechazada. Se eliminó el contenedor, se corrigió el runner con `--auth-host=scram-sha-256 --auth-local=scram-sha-256` y se añadió una aserción sobre **todas** las reglas HBA, además del login negativo. Los reportes históricos M1/M2 no acreditan validación de contraseña; la suite completa posterior reemplaza esa evidencia de autenticación. No se amplió ningún privilegio para corregirlo.

Suite completa M3 ejecutada correctamente tras la corrección: T2C-01–15 (04/05/10/11/12 PARTIAL por eventos de 3AB), tres comprobaciones Foundation, dos adicionales M2 y cuatro de seguridad. Las carreras se ejecutan con sesiones PostgreSQL simultáneas y se observa el lock concedido/en espera usando pg_locks/pg_stat_activity: revocación primero impide el nuevo efecto; efecto primero confirma antes de revocación; una confirmación no permite ejecutar después de revocar la capacidad de ejecución. El fallo de alias inyectado revierte entidad/receipt/request; al retirarlo, el mismo request aplica una sola vez. Sin workers ni ciclo de eventos.

## M4 y pendientes de revisión

La revisión M4 añadió oráculo de evidencia sintético read-only: declarar `explicit_attestation` en el cliente no basta; el servidor exige referencia, ámbito y referente coincidentes en ese fixture, sin permitir escrituras del agente. También evita escoger un homónimo arbitrario al proponer una revisión de alias. Se probaron fuentes falsas/ajenas/retiradas, replay después de revocación de lectura, confirmación concurrente idempotente y doble ejecución de la misma clave. Los edificios 701/706 comparten sitio para comprobar separación por edificio. La suite de revisión completó 28 escenarios sin fallos (23 PASS, 5 PARTIAL del contrato original).

La suite de revisión anterior corresponde a HEAD `c8f10b8` con árbol modificado, no a una ejecución limpia de b744d8c. Después, la eliminación de `S701` todavía usada por `Lab.grant(scope=S701)` hizo fallar al cargar el intento desde b744d8c, sin casos ejecutados. La corrección ef1afb8 restauró únicamente esa constante. [Investigación, salidas y validez de reportes](evidence/2026-11-17-tramo3a-results.md#5-investigación-del-nameerror-y-validez-histórica).

Contrato versionado sin cambios en este cierre: [INTEGRATION_3A_V1](INTEGRATION_3A_V1.md). Ejecución final desde `ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f`, árbol limpio **al iniciarla**, completada: 23 PASS y 5 PARTIAL, limpieza verificada. [Reporte final](evidence/3a-final.json) y [matriz](evidence/2026-11-17-tramo3a-results.md). El commit documental posterior tiene otro SHA y no se presenta como código nuevamente probado. No se repitió la suite ni se modificó implementación durante el cierre. Supabase Auth/JWT/Data API y uso por agentes reales siguen NOT RUN. No implementar evento, watchdog, ingesta ni Work real.

**Reserva expresa del propietario:** `explicit_attestation` y la separación entre creación autónoma B+ y confirmación expresa siguen pendientes de revisión externa/contractual. El oráculo solo valida coincidencias de referencias sintéticas; no acredita existencia física. Las aserciones exitosas no aprueban esa regla como política definitiva. Las elecciones descritas son comportamiento del prototipo para revisión, sin nuevas decisiones arquitectónicas en este cierre; publicar no implica aprobación técnica.

## Fuentes técnicas consultadas

- [PostgreSQL 17: funciones y SECURITY DEFINER](https://www.postgresql.org/docs/17/sql-createfunction.html).
- [PostgreSQL 17: Row Security](https://www.postgresql.org/docs/17/ddl-rowsecurity.html).
- [PostgreSQL 17: locks](https://www.postgresql.org/docs/17/explicit-locking.html).
- [PostgreSQL 17: session_user/current_user](https://www.postgresql.org/docs/17/functions-info.html).
- [Docker run](https://docs.docker.com/reference/cli/docker/container/run/) y ayuda real `docker run --help`; se usa `stop --timeout` tras observar la deprecación de `--time`.

## B4-D13 (implementación posterior) — dos rutas de evidencia, pendiente de pruebas

El propietario aprobó diferenciar creación autónoma B+ con `explicit_attestation` verificada contra el oráculo sintético independiente, frente a creación mediante una **declaración expresa de existencia del propietario**, autenticada, que Identity registra como `owner_reported`. La declaración no demuestra existencia física, no crea registros operativos Work y no concede permisos B+.

El cambio extiende `foundation.confirm_identity` con el argumento opcional `attested_reference`; una aprobación genérica sin afirmación expresa permanece pendiente, y una afirmación sobre otro referente se rechaza. `identity.confirm_or_execute` comprueba evidencia según la ruta y agrega `evidence_kind` y `evidence_ref` al recibo. Las pruebas anteriores de confirmación ahora aportan un referente expreso; se agregó `SEC-owner-explicit-attestation` con casos negativos.

**Estado de verificación de esta revisión: NOT RUN.** El reporte final 23 PASS / 5 PARTIAL corresponde solamente al commit histórico `ef1afb8`. No debe atribuirse a la versión modificada. Antes de fusionar 3A se deberá ejecutar desde el nuevo commit en un contenedor PostgreSQL 17 local nuevo, aislado y sintético:

```powershell
python scripts/run_3a.py --stage all --report work/3a-owner-attestation.json
```

Registrar un nuevo SHA de código probado y el reporte correspondiente. Supabase Auth/JWT/Data API, agentes reales y 3AB/3B continúan NOT RUN y sin autorización.
