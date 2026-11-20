# Beta 4 — Captura conversacional controlada + Identity, prueba alojada

**Fecha:** 2026-11-20 UTC. **Únicamente fixtures sintéticos** en el proyecto Supabase Beta 4 `lgobfwjdtdnbwcarnlil`. Beta 3 sin cambios.

## Qué se instaló y qué NO

- Contrato privado `foundation.pilot_capture_conversation(source_ref,raw_text,input_mode,attachment_refs)`. `source_ref` debe comenzar por `sim-`; entrada `text` o `voice_transcript` (solo **transcripción proporcionada**, no reconocimiento de audio real), 1–8000 caracteres.
- Permite 0–10 referencias **ficticias y opacas** `{"kind":"image_ref","ref":"synthetic://..."}`; no carga fotos, no extrae texto de imágenes, no almacena bytes y rechaza direcciones URL externas. No es integración de la bandeja de ChatGPT ni un agente de escucha automática.
- Delegación a la captura inmutable F0 con respuesta `RECEIVED/DUPLICATE`; el F0 legado requiere `verified_agent_id`, así que se usa UUID fijo de **namespace de transporte sintético** (NO constituye verificación individual de agente). No se añadió una obligación de identificación de proveedor, de acuerdo con decisión del propietario.
- Nuevo registro privado, **append-only** `identity.pilot_scope_review`, con histórico versionado de resultados y candidatos: `UNKNOWN_SITE`, `UNKNOWN_UNIT`, `AMBIGUOUS_UNIT`, `UNKNOWN_EQUIPMENT`, `MISSING_SCOPE`, `MISSING_UNIT`, `RESOLVED_UNIT` y `RESOLVED`.
- `identity.pilot_scope_assess(event_id,site,unit,equipment)` obtiene solamente identidades previamente registradas, aplica contexto de propiedad y registra resultado; **no inventa ni crea Identity ni Work**. `identity.pilot_scope_latest(event_id,limit)` devuelve último dictamen; cualquier evaluación diferente se agrega como otra revisión inmutable, y repetir la misma devuelve `DUPLICATE`.
- Work continúa aplicándose **solo** tras una interpretación versionada separada por F3 y validación de identidad. La identidad resuelta no demuestra por sí sola que una reparación se hizo.
- Las funciones permanecen en esquemas privados, `SECURITY INVOKER`, con permisos revocados a `anon`, `authenticated` y `service_role`. Nueva tabla con `ENABLE/FORCE ROW LEVEL SECURITY`, sin políticas públicas.
- **No existe todavía canal automático desde la conversación de ChatGPT** hacia esta RPC. **No se habilitan mensajes o fotografías reales**, no se crea `office` ni se cambian trabajos canónicos de Beta 3.

## CI y migración

- [PR #28](https://github.com/Seyllc/ariel-os-beta4/pull/28), SQL `experiments/intake/pilot_conversation_identity.sql` Git blob `718c7af5992590e4a77958e0e0f4646f17125dea`.
- [GitHub Actions PG17 run #44728778829 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44728778829), todas las regresiones F0–F5 y P0 hardening más tres verificaciones del intake: `INTAKE FLOW PASS`, `INTAKE RE-EVALUATION PASS`, `INTAKE NEGATIVE PASS`.
- Supabase `apply_migration`: nombre `beta4_controlled_conversation_identity_synthetic`, resultado `success:true` (versión exacta: verificar con `list_migrations`).

## Prueba real entre GitHub y Supabase, pero contenido ficticio

1. **Captura primero**: llamada desde conector a `foundation.pilot_capture_conversation` con `source_ref=sim-hosted-capture-20261120-001` y texto enteramente ficticio sobre limpiar el filtro de un ventilador. `input_mode=voice_transcript`, referencia de imagen **ficticia** `synthetic://fixtures/ventilation_demo_s11`; fuente inmutable `cc9681e8-25d1-4516-809d-1087a5fa5cb3`, recibo `RECEIVED`. No se transmitió audio ni imagen real.
2. **Identity inicialmente desconocida**: evaluación sobre `DEMO-S11` sin sitio devolvió `UNKNOWN_UNIT` versión 1; `candidate_ids=[]`, sin fabricar Work.
3. Registro explícito de dos sitios sintéticos (`Nube Claro Lab`, `Nube Oscura Lab`) con la misma unidad `DEMO-S11`: reevaluación sin sitio devolvió `AMBIGUOUS_UNIT`, **dos candidatos**, revisión 2; no se eligió ninguno por conjetura.
4. Al añadir `site=Nube Claro Lab`, faltaba el equipo `Ventilation Unit X1`: `UNKNOWN_EQUIPMENT`, revisión 3. Tras registrarlo explícitamente en la unidad correcta, nueva evaluación devolvió `RESOLVED`, revisión 4, con IDs exactos: sitio `bbbfa4a3-e259-4b78-be40-521a192d487b`, unidad `b14da018-cd82-4516-ab27-e05088030dc4`, equipo `66d12469-bdd7-414d-bd61-770d093fcaf2`.
5. Solo después se envió interpretación estructurada `domain=work`, `action=clean_filter`, `pending=["verify_airflow"]`, revisión F3 `2ebccf8f-97d0-4ef7-9067-3bf180e339cb`; se creó **1 Work claim** `950f8349-beb4-4795-a6be-e2e332b9d92d` y **1 pendiente** `eb89556a-4950-4162-a8b0-ccb191e6c111`. El evento pasó a `DONE`; `work.pilot_operational_receipts` devolvió `APPLIED/PENDING_CREATED`.
6. Reintento de captura, mismo texto/mismo contenido y clave → `DUPLICATE`, **mismo event_id**, sin crear evento nuevo. Reintento de Identity resuelta → `DUPLICATE` sobre revisión 4, sin crear revisión adicional.
7. Consulta independiente: **20 eventos en total, 20 explícitamente sintéticos**; para este evento **1 Work claim, 1 pendiente y 4 versiones de Identity**. Permisos de acceso directo a funciones en roles públicos: `false`.

## Riesgos y siguientes gates

**Estado:** PASS para el **piloto controlado**. **NO GO** para datos reales. Persistir una transcripción de audio enviada por el conector no es escuchar automáticamente el dictado en Android. La referencia sintética de imagen no es un upload. La evaluación es un contrato Identity **sintético**, basado en etiquetas y catálogo previamente registrado, no resuelve aún alias históricos ni entidades reales. El legado `verified_agent_id` de F0 usa un identificador técnico común para este transporte sintético y su nombre NO implica autenticación de agentes.

Antes de trabajar con mensajes reales: preparar una interfaz de entrada autorizada que envíe los datos con controles de privacidad y confirmación de persistencia, vinculación documental/visual sin almacenar fotos en Git público, Identity canónica y correcciones de identidad, observabilidad de ingesta y tratamiento de fallos. La nueva ruta puede usarse como referencia experimental, no como base productiva hasta probar estos requisitos.
