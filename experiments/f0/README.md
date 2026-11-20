# F0 — Baseline de Foundation (prototipo SQL aislado)

**Fecha:** 2026-11-19. **Fase:** primer incremento ejecutable **F0 parcial**. Estado **NO DEPLOY / P1 NOT RUN** hasta que las pruebas de CI registren su resultado exacto. Fuente contractual: CORE v1.0; B4-D01–D13; decisiones P-E2E-01–04 aprobadas (datos B, persistencia B, autenticación C, reescritura B) registradas en la [PR #12](https://github.com/Seyllc/ariel-os-beta4/pull/12). Esta rama se construyó desde **main** para evitar fusionar por adelantado la propuesta documental o el código legado 3AB.

## Objetivo limitado

Demostrar con **PostgreSQL 17 sintético y desechable** un punto inicial de **Foundation capturando sin identidad de dominio conocida** y separar:
- **Hecho canónico inmutable:** `foundation.event` con fuente, referencia de fuente, transcripción cruda/payload, hash SHA-256 generado en servidor, `occurred_at`, `recorded_at`, `verified_agent_id`.
- **Estado técnico mutable y reconstruible:** `foundation.event_processing` (no semántico, no Work) + `foundation.event_transition` append-only con transiciones de auditoría en la **misma transacción**.
- **Idempotencia:** una referencia `(source_kind,source_ref)` solo admite un cuerpo; reintentos idénticos devuelven el mismo ID, cuerpo distinto exige una referencia versionada. No se pierde/oculta el conflicto.
- **Permisos cerrados:** esquema privado, RLS habilitada y forzada sin políticas de exposición, `EXECUTE` público revocado. Nadie externo tiene aún un endpoint de captura.

El prototipo **no** contiene identidades ni relaciones de Work, por lo que no puede perder eventos de ubicación desconocida. Un recibo `RECEIVED` significa **solo** que se guardó el evento y fue encolado atómicamente, no que ya fue interpretado o aplicado a Work.

## Límites técnicos importantes

1. **La función `foundation.capture_event_internal(..., p_verified_agent_id)` no autentica agentes.** Su nombre y parámetro documentan una precondición de confianza: solo debe invocarse tras verificar criptográficamente el agente y sus capacidades por el gateway y Foundation. Se usa únicamente bajo el usuario administrador en tests. **PROHIBIDO** conceder `EXECUTE` a `authenticated`, `anon`, `service_role` o exponerla en Data API/MCP. Sin gateway seguro, no hay entrada de producción.
2. Las transiciones auditadas solo almacenan rol SQL ejecutor; la identidad auténtica del agente que ejecute el worker es futura. No se declara auditoría completa por agente.
3. Estados QUEUED/PROCESSING/INCIDENT son **prototipo técnico F0**, no contrato definitivo ni recibo semántico APPLIED/REJECTED/AWAITING_CONFIRMATION. Lease/retries/watchdog aún NO IMPLEMENTADOS.
4. Los adjuntos en Storage, el gateway MCP, Auth propietario, grants, Identity, correcciones Work, revalidación y lectura progresiva están fuera de este primer incremento.
5. **No es migración Supabase todavía.** Debido a que la CLI no está disponible en este entorno, el SQL reside en `experiments/f0/foundation.sql`. Antes de usarlo en Supabase, generar una migración oficial vía `supabase migration new` desde un entorno con CLI y ejecutar las pruebas/asesoría de seguridad; no renombrar arbitrariamente este experimento como migración.
6. Supabase CLI **v3** (noviembre 2026) ejecuta operaciones DB localmente por defecto; acceso remoto requiere `--remote` y cambios alojados necesitan consentimiento explícito. No añadir credenciales ni comandos remotos a CI: https://supabase.com/changelog/supabase-cli-v3
7. Este experimento no se instala en el proyecto real `Ariel OS Beta 4` (`lgobfwjdtdnbwcarnlil`) hasta completar verificación y aprobación de despliegue. **NUNCA** ejecutar sobre Beta 3 `SSPM OS`.

## Pruebas propuestas / evidencia

Los archivos `tests/f0/foundation_smoke.sql` y `.github/workflows/f0-foundation.yml` prueban sobre PostgreSQL 17 descartable:
1. captura de evento sin propiedad/unidad resuelta;
2. almacenamiento del texto y timestamp, hash de 64 caracteres;
3. replay idempotente, sin eventos duplicados;
4. conflicto por fuente editada, no segundo evento silencioso;
5. rechazo de sobre inválido;
6. cola QUEUED inicial creada atómicamente;
7. cada actualización técnica crea una entrada de `event_transition`;
8. `event` y `event_transition` rechazan UPDATE/DELETE, estado técnico rechaza DELETE;
9. sin USAGE/SELECT/EXECUTE para rol ajeno;
10. RLS ENABLE + FORCE presente en las tres tablas.

**Ejecución CI:** al abrir PR hacia main, GitHub Actions ejecutará SQL en servicio `postgres:17` y guardará salida `f0-foundation-pg17.log`. **No declarar PASS antes de ver la salida del runner**. Sin conexiones a Supabase ni secretos. Se debe verificar que la ejecución realmente ocurrió; si no, marcar NOT RUN.

## Endurecimiento tras revisión (2026-11-19) — [PG17 CI PASS en alcance sintético]

Tres hallazgos de la revisión de la PR #13, con parche y aserciones en `tests/f0/foundation_hardening.sql`:

1. **TRUNCATE.** Los triggers por fila no se disparan con `TRUNCATE`, que vaciaba la historia canónica y el diario de transiciones. Se añaden triggers `BEFORE TRUNCATE` por sentencia en las tres tablas (también cubren `CASCADE` y `TRUNCATE` multitabla). Límite residual: un superusuario o dueño puede deshabilitar triggers o usar `session_replication_role = replica`; eso lo cubre el diseño de roles y la auditoría, no este prototipo.
2. **Alcance de la referencia de fuente.** La unicidad pasa de `(source_kind, source_ref)` a `(verified_agent_id, source_kind, source_ref)`. Con la clave global, un agente B podía saber que A usó una referencia (por `DUPLICATE` y su `event_id`, o por el error de conflicto) y reservarla. **Decisión asociada:** dos agentes que registran la misma fuente real producen dos eventos; la deduplicación entre agentes es semántica y pertenece al Runtime (B4-D08). Alternativa si se prefiere unicidad global: un recibo por agente que apunte al evento canónico, sin exponer su id.
3. **Roles estilo Supabase.** Se crean `anon`, `authenticated` y `service_role` (`BYPASSRLS`) en el laboratorio y se comprueba que no tienen privilegios sobre esquema, tablas, secuencias ni funciones **existentes en el momento de la prueba**, ni ACL a `PUBLIC`. Se comprueba también que un rol `BYPASSRLS` accede si se le concede `GRANT`: la barrera es el privilegio SQL, no RLS. **No se ha probado el ACL de objetos futuros**: `ALTER DEFAULT PRIVILEGES IN SCHEMA foundation REVOKE EXECUTE...` no elimina por sí solo el `EXECUTE` global por defecto para futuras funciones del mismo creador. Antes de incorporar nuevas funciones con permisos elevados, definir propietario de objetos dedicado, default privileges efectivos de ese propietario y pruebas tras crear la función; no alterar predeterminados globales de `postgres` en Supabase de forma incidental.

Verificación local (PostgreSQL 16, desechable): el conjunto completo pasa; la prueba falla contra el SQL original (H1) y al revertir cada parche por separado (H1 sin triggers, H2 sin alcance por agente). PostgreSQL 17 CI: **PASS** [GitHub Actions run 44591925375](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44591925375), SHA SQL parcheado `7e3c1808b880a11d79a80743ca63238d627bc927`. El log confirma `F0 HARDENING PASS` para H1–H3. Es una prueba de laboratorio, no verificación de permisos/defaults sobre objetos futuros ni despliegue Supabase.

## Próximos gates

- **F0 siguiente:** implementar autorización híbrida de agentes y propietario con scopes/capacidades en Foundation, probar impersonación, revocación concurrente, token expirado, bypass de RLS; solo después permitir invocar captura desde una red externa.
- **F1:** conexión real ChatGPT Android → gateway seguro → recibo duradero de evento, con fotografía privada cuando el flujo de adjuntos esté autorizado.
- **P1:** dos agentes recuperan/corrigen contexto con Work mínimo, identidad ambigua y pruebas de aislamiento. Ninguno de estos gates es PASS por instalar F0.

## Evidencia de plataforma (solo lectura)

El proyecto dedicado `Ariel OS Beta 4` está ACTIVE_HEALTHY, región `us-east-2`, Postgres 17.12. La inspección del 19-nov-2026 devolvió cero tablas de aplicación en `public`, cero Edge Functions y cero migraciones. Ningún cambio SQL fue aplicado en cloud durante esta sesión.
