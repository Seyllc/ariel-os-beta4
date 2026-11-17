# Implementación 3A — registro incremental

**Estado:** EN CURSO; PR #10, misma rama `impl/tramo-3a-foundation-identity`.
Las elecciones físicas de este documento son propuestas de implementación para revisión; no nuevas decisiones atribuidas al propietario. Solo PostgreSQL local sintético. No 3AB/3B.

## Preflight reanudado — 2026-11-17

El propietario reportó Docker operativo. Codex comprobó por separado Docker Desktop 4.99.0, Engine/CLI 29.9.3, contexto `desktop-linux`, endpoint local `npipe:////./pipe/dockerDesktopLinuxEngine`. El CLI existe en `%LOCALAPPDATA%/Programs/DockerDesktop/resources/bin/docker.exe`, aunque el PATH heredado de esta sesión no lo incluye.

Se inició un contenedor **nuevo**, red `none`, sin puertos publicados, PGDATA en tmpfs de 256 MiB, sin montajes persistentes y `--rm`. Se conectó por SQL a `ariel_3a`, comprobó PostgreSQL **17.12**, creó una tabla sintética, insertó una fila y verificó `count(*)=1`. Después se detuvo y comprobó que desapareció. Imagen oficial fijada: `postgres@sha256:0d938e975177bef9f1f61f3f9dbcf2e0aa0a139568f66d3415ed8892eb97f6ac` (Linux amd64). El bloqueo previo queda resuelto; su evidencia histórica se conserva.

## M1 Foundation

`sql/001_foundation.sql`: actores de servidor separados de referentes, capacidades explícitas por actor/dominio/operación/contexto/finalidad/vigencia, versión y revocación; auditoría mínima. Solo una sesión PostgreSQL autenticada como actor propietario puede conceder/revocar. Las pruebas usan sesiones TCP SCRAM con contraseñas efímeras generadas en memoria; no confían en `SET ROLE`, `owner=true`, un actor enviado por cliente ni GUC/JWT del cliente.

Roles sin login separados para propiedad de tablas y ejecución de funciones, sin superuser ni BYPASSRLS. Tablas privadas, RLS forzada y permisos mínimos; funciones SECURITY DEFINER con search_path fijo, referencias calificadas y EXECUTE revocado de PUBLIC por defecto. La identidad efectiva se toma de `session_user`.

Elección deliberadamente simple: un lock transaccional serializa APIs y revocaciones de este MVP de un propietario. READ COMMITTED obligatorio; snapshots antiguos se rechazan. El lock se retiene hasta commit/rollback, por lo que revocar primero impide el efecto posterior y un efecto que gana el lock puede confirmar antes de la revocación. El costo es menor concurrencia; no se promete rendimiento de producción ni protección completa contra denegación de servicio de un cliente SQL malicioso.

Reproducción: `python scripts/run_3a.py --stage m1 --report work/m1-report.json`. El runner verifica endpoint local, crea siempre una base/contenedor nuevos, usa credenciales efímeras, conecta por loopback dentro del contenedor sin publicar puertos y limpia incluso tras fallos. No acepta una URL de una base existente. Resultados: `M1-context-revocation`, `M1-authentication-boundary`, `M1-validity` ejecutados correctamente; no acreditan todavía la matriz Identity ni carreras entre confirmación y efecto.

## Pendientes

M2 Identity, M3 efectos/carreras y M4 suite/contrato de consumo para 3AB. Supabase Auth/JWT/Data API y uso por agentes reales siguen NOT RUN. No implementar evento, watchdog, ingesta ni Work real.

## Fuentes técnicas consultadas

- [PostgreSQL 17: funciones y SECURITY DEFINER](https://www.postgresql.org/docs/17/sql-createfunction.html).
- [PostgreSQL 17: Row Security](https://www.postgresql.org/docs/17/ddl-rowsecurity.html).
- [PostgreSQL 17: locks](https://www.postgresql.org/docs/17/explicit-locking.html).
- [PostgreSQL 17: session_user/current_user](https://www.postgresql.org/docs/17/functions-info.html).
- [Docker run](https://docs.docker.com/reference/cli/docker/container/run/) y ayuda real `docker run --help`; se usa `stop --timeout` tras observar la deprecación de `--time`.
