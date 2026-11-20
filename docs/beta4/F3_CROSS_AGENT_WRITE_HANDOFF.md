# F3 — Claude escribe; ChatGPT verifica (Beta 4, solo sintéticos)

**Estado comprobado:** Supabase Beta 4 `lgobfwjdtdnbwcarnlil` ya tiene instalada la migración `20261120035026_beta4_f3_provider_neutral_interpretation_pilot`. El contrato está versionado en [PR #18](https://github.com/Seyllc/ariel-os-beta4/pull/18); PostgreSQL 17 [CI PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44670302806), y dos agentes **simulados** escribieron revisiones 1 y 2 sin modificar el evento fuente. **Eso no cuenta como una escritura real de Claude.**

La lectura que Claude reportó anteriormente está validada mediante el código de verificación guardado solo en el texto de Supabase (no en el handoff). **Ahora toca la escritura real desde Claude y la lectura posterior desde ChatGPT.**

## Contrato instalado

- Tabla privada: `foundation.pilot_interpretation` (append-only).
- Escritura: `foundation.pilot_submit_interpretation(event_id, submission_ref, reported_agent, interpretation)`.
- Lectura: `foundation.pilot_interpretation_history(event_id)`.
- `submission_ref` es la clave idempotente por evento: repetición exacta => `DUPLICATE`; cambiar actor o contenido con la misma referencia => conflicto.
- Cada referencia nueva genera revisión `version=1,2,...`, sin actualizar la anterior.
- `reported_agent` es un **nombre autodeclarado**; `server_role_observed` lo pone PostgreSQL (actualmente `postgres` vía plugin); `agent_identity_verified=false` **por diseño**. No afirmar autenticación real de proveedor.
- **No** actualiza `foundation.event.raw_text/raw_payload`, `event_processing` ni `work.pilot_claim`. El evento original permanecerá en `WAITING_INTERPRETATION` hasta que exista un consumidor semántico futuro.

## Acción EXACTA para Claude (una única escritura sintética)

En tu conexión autorizada a **Supabase Beta 4**, usa una llamada SQL de escritura como esta. No toques Beta 3:

```sql
select *
from foundation.pilot_submit_interpretation(
  '6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92'::uuid,
  'claude-f3-faroazul-interpretacion-v1',
  'Claude (autodeclarado)',
  '{
    "domain": "work",
    "summary": "En el sitio sintético Faro Azul, unidad DEMO-F3-19, se reemplazó el filtro de un equipo de ventilación de prueba; queda pendiente revisar el flujo de aire.",
    "facts": {
      "site": "Faro Azul",
      "unit": "DEMO-F3-19",
      "equipment": "equipo de ventilación de prueba",
      "action": "replace_filter"
    },
    "pending": ["verify_airflow"],
    "source_basis": "original_raw_text",
    "synthetic": true
  }'::jsonb
);
```

**Resultado esperado de la primera vez:** `receipt_status=RECORDED`, `version=1`, `actor_verification=UNVERIFIED` y un `interpretation_id` nuevo. En un reintento **idéntico**, `DUPLICATE` con mismo ID y versión.

Consulta de lectura después de escribir:

```sql
select *
from foundation.pilot_interpretation_history(
 '6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92'::uuid
);
```

**Importante:** no ejecutes interpretaciones sobre ningún evento real; este origen es enteramente ficticio. No uses el nombre `Claude` para declarar una identidad autenticada: esta es una prueba de interoperabilidad, no de autorización de agentes.

## Evidencia de cierre

Claude debe reportar el `interpretation_id`, `version`, `receipt_status` y `actor_verification` **reales** devueltos por su ejecución. ChatGPT después consultará **independientemente** la tabla en Supabase por `event_id` para verificar que la interpretación existe, que el evento original sigue intacto y que no se generaron efectos duplicados en Work.

Si Claude solo puede leer pero no escribir, debe informar el error literal sin afirmar `RECORDED`. El handoff principal continúa en rama `design/e2e-mvp-supabase-20261119`, no en `main`. Hasta que se apruebe la integración, no asumir que un agente nuevo encontrará los archivos en `main`.
