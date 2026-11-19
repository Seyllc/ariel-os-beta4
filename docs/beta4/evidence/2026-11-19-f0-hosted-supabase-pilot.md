# Evidencia — F0 alojado en Supabase Beta 4 (piloto funcional)

**Fecha:** 2026-11-19 UTC. **Resultado:** captura y recuperación alojadas **PASS**; procesamiento semántico y autenticación por agente **NOT RUN**.

## Contexto y alcance autorizado

El propietario dio prioridad expresa a comprobar que el sistema funcione antes de bloquear el avance con verificaciones de seguridad. Se utilizó solamente el **plugin de Supabase ya conectado a ChatGPT**, sin servidor MCP personalizado ni laptop. No se tocó SSPM OS/Beta 3; no se ingresaron datos reales.

Proyecto destino único: `Ariel OS Beta 4`, ref `lgobfwjdtdnbwcarnlil`, PostgreSQL 17.12.

## Migración alojada efectivamente aplicada

- Supabase `apply_migration`: **success=true**.
- Nombre: `beta4_f0_foundation_capture_pilot`.
- Versión observada en `list_migrations`: `20261119225009`.
- Fuente: `experiments/f0/foundation.sql`, blob SHA GitHub `b8d906b533890a2df54d5eb919023621d7f6a94f`; se retiraron únicamente los comandos envolventes `BEGIN;` y `COMMIT;` para su ejecución como migración alojada.
- Objetos comprobados: `foundation.event`, `foundation.event_processing`, `foundation.event_transition` (todos con RLS), cinco funciones Foundation. No se desplegó `agent_authorization.sql`, Identity, Work, Storage ni Edge Functions.

## Prueba REAL desde el plugin (dos llamadas SQL separadas)

Llamada 1: `foundation.capture_event_internal` con evento **sintético**, referencia `synthetic-beta4-20261119-f0-001`, `source_kind=chatgpt-plugin-pilot`, identidad **ficticia/no verificada** `00000000-0000-4000-8000-00000000f001`, propiedad/equipo `null`.

**Recibo alojado:**
- `event_id=0170cbb1-ff53-4261-8a5c-948dd43fb718`
- `receipt_status=RECEIVED`
- `content_hash=2de731c7369d844fa4012ed8a4af05b8f0c50c3202e76b004e6a34f0b807f9d1`.

Llamada 2: `SELECT` por el UUID en la DB alojada devolvió el texto y JSON originales, `technical_state=QUEUED`, `attempts=0`, `audit_transitions=1`.

Llamada 3: repetición exacta con el mismo `source_kind/source_ref` y cuerpo devolvió **`DUPLICATE` con el mismo UUID y hash**, sin crear un segundo evento.

Comprobación posterior: `events_for_source=1`, `queue_rows=1`, `transitions=1`. Migración y tres tablas confirmadas por herramientas Supabase en su proyecto alojado. La auditoría demuestra **encolado técnico**, no que Identity/Work hayan aplicado el evento.

## Limitaciones sin bloquear el prototipo

1. El plugin `execute_sql` se ejecuta como `postgres` y no aporta `auth.uid()`/JWT a la sesión. El parámetro `verified_agent_id` es **ficticio en este piloto**, no una autenticación real. Por ello no declarar pruebas de autorización entre agentes.
2. La operación de captura funciona como llamada SQL desde ChatGPT mediante el plugin existente; no se ha probado todavía otro agente, adjuntos, entrada de voz/foto automatizada, resolución de propiedad o aplicación semántica Work.
3. El asesor de seguridad devuelve tres avisos informativos `rls_enabled_no_policy`: las tres tablas privadas tienen RLS habilitada sin políticas (cierre intencional); no son prueba de fallo de la captura por SQL administrativo.
4. El código de laboratorio estaba señalado como **NO DEPLOY** antes de la nueva decisión del propietario; esta evidencia registra el cambio de estado real, sin confundirlo con un despliegue validado para producción.
5. Sin merge GitHub de PR #12/#13/#14 y sin datos reales. El canal aprobado sigue siendo **plugin Supabase**, no MCP personalizado.

## Próximo hito

Realizar una **captura útil pero controlada desde una conversación** y recuperarla por consulta natural mediante el plugin; luego agregar interpretación/equipo/propiedad y el worker de procesamiento. No bloquear la prueba funcional por la autorización granular futura, pero tampoco atribuir a un actor real una identidad no verificada.
