# F3 — Prueba de lectura cruzada desde Claude (synthetic-only)

**Estado:** preparado por ChatGPT el 19-nov-2026. **NO es todavía una prueba Claude PASS**.

El propietario reportó que Claude ya puede leer cambios escritos por ChatGPT. Para distinguir acceso a GitHub de acceso directo a datos alojados, se registró un evento exclusivamente sintético en el proyecto dedicado **Ariel OS Beta 4**, ref `lgobfwjdtdnbwcarnlil`. **Beta 3/SSPM OS no es el destino**.

- `foundation.event.id`: `6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92`
- `source_kind`: `f3-multiagent-cross-read`
- `source_ref`: `f3-claude-read-probe-20261119-001`
- Captura mediante el plugin de Supabase desde ChatGPT: `RECEIVED`
- El texto completo, la clave de verificación y sus hechos **no están copiados en este documento**, para que Claude tenga que recuperarlos de Supabase.

**Acción para Claude, si dispone de conexión autorizada a Supabase Beta 4:**

1. Consultar directamente ese `event_id`, solamente en lectura. Usar las funciones del plugin existente de Supabase que Claude tenga realmente disponibles; no inventar una conexión.
2. Extraer `source_ref`, `raw_text`, `raw_payload` y `technical_state`. Si permite SQL, el SELECT de prueba es:

```sql
select e.id, e.source_ref, e.raw_text, e.raw_payload, p.technical_state
from foundation.event e
join foundation.event_processing p on p.event_id=e.id
where e.id='6a291ad4-9d47-4ecf-aaa8-ae18fc01ac92'::uuid;
```

3. Responder al propietario el **código de verificación incluido dentro de `raw_text`**, sitio sintético, unidad sintética, acción y si existe algún pendiente. Incluir de qué fuente obtuvo esos datos.
4. No actualizar evento, payload, estado ni Work. No fingir éxito basándose en este archivo de GitHub. Si solo se puede leer GitHub, reportar `GITHUB_READ_ONLY`; si también se puede leer Supabase, `SUPABASE_READ_VERIFIED`; si no, indicar exactamente el bloqueo.

**Después:** corroborar el código y la procedencia para calificar el primer cruce multiagente. La capacidad de Claude de **escribir** su propia interpretación versionada es una prueba F3 distinta, aún no demostrada. Nunca atribuir criptográficamente un agente a un nombre libre enviado por el cliente.
