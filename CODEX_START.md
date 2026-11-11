# Instrucción inicial para Codex — Ariel OS Beta 4

**Instrucción de primera sesión. Este archivo ya está versionado en el repositorio. Lee primero `docs/beta4/CORE.md` (documento rector v1.0 de todo Ariel OS), luego `AGENTS.md`, `docs/beta4/DECISIONS.md` y `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`.**

Actúa como arquitecto de PostgreSQL/Supabase y sistemas modulares orientados a eventos. Tu tarea es **ejecutar únicamente el TRAMO 1**, definido en la sección «Ejecución de Tramo 1» de este archivo y en el `docs/beta4/ROADMAP.md` **ya existente**. Léelo, verifica su estado y actualízalo con evidencia; no avances al Tramo 2.

## Identidad del proyecto y límites

- Repositorio nuevo y autoridad de desarrollo: **`Seyllc/ariel-os-beta4`**, **privado**, ya creado. Verifica existencia, rama y permisos de push antes de actuar; no improvises otro destino.
- Repositorio histórico: `Seyllc/SSPM-OS`, rama `main`, **solo lectura**.
- Supabase Beta 3: project ID `tfxgsndeaebctdatueox`, **solo lectura durante todo el desarrollo, incluso `projects.progress_events`, salvo autorización explícita del propietario para una operación concreta**.
- Sistema **personal de un solo propietario**, sin diseño multi-tenant. Plataforma inicial PostgreSQL/Supabase; monolito modular.
- **Cero migración de datos reales** de Beta 3; únicamente estructura nueva y pruebas sintéticas. No implementar la base de datos ni migraciones SQL en el Tramo 1.
- No guardar secretos, credenciales, dumps ni datos reales de Personal/Health/Therapy/Finance/GPS en Git.

## Paquete de decisiones que debes incorporar

**Los nueve documentos iniciales ya están publicados y versionados:** `README.md`, `AGENTS.md`, `CODEX_START.md`, `docs/beta4/CORE.md` (v1.0, primer documento rector de todo Ariel OS), `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md`, `docs/beta4/ROADMAP.md` y `docs/beta4/HANDOFF.md`. **No los recrees ni sobrescribas a ciegas.** Lee, compara, verifica fuentes y completa las secciones pendientes de Tramo 1. Ante contradicción, prevalece el CORE v1.0 en propósito; documenta conflictos sustantivos y solicita resolución. No conviertas requisitos aprobados en propuestas ni propuestas en hechos.

Decisiones destacadas:

1. **B+ Autonomía progresiva:** evidencia ≠ autorización. Permisos por agente/dominio/operación/contexto; ampliación explícita, auditoría, revocación y cero autoasignación de privilegios.
2. **Confirmaciones híbridas:** bloqueo de tarea activa → pregunta inmediata; resto → bandeja compartida durable. Sin respuesta → sigue pendiente, no se asume aprobación. Dedupe y reanudación tras revalidación.
3. **Identidades desconocidas:** proponer/confirmar bajo regla inicial. En el futuro, permitir creación autónoma solo cuando exista **política aprobada** y evidencia/cadena de identidad inequívocas. Ejemplo de edificios 701 y unidades 701A/701B bajo sitio Bracewood; `701C` aislado no se auto-crea por patrón nominal.
4. **Ingesta:** los resultados semánticos estables son `APPLIED`, `REJECTED`, `AWAITING_CONFIRMATION` (espera humana reanudable). Agotamiento técnico crea un incidente operacional trazable con resultado semántico pendiente, nunca un rechazo ficticio ni un cuarto resultado semántico.
5. **Continuidad universal:** runtime compartido para ChatGPT, Claude, Codex y futuros agentes autorizados; no depende de memorias privadas de modelos.
6. **GPS/horas/traslados:** módulo futuro reservado, dato sensible; consentimiento y privacidad.
7. **Una persona propietaria:** no multi-tenancy ni complejidad SaaS por defecto.
8. **Relaciones:** priorizar contexto y patrones de reparación, no historial legal de titularidad (`beta4_relationship_operational_priority`).
9. **Router y recuperación:** el CORE v1.0 exige procesamiento multidominio `FR-ROUTE` y Progressive Retrieval `FR-RETRIEVAL` con aislamiento, procedencia, ambigüedad y pruebas; el diseño en detalle corresponde al Tramo 2.

## Acceso y recuperación de Beta 3

Antes de analizar: verifica el MCP de Supabase. En el proyecto exacto ejecuta, en este orden:

```sql
select public.ariel_os_probe();
select public.ariel_os_bootstrap_r0();
```

Usa el índice completo `public.ariel_os_index()` únicamente para recuperar campos puntuales, empezando por `write_policy`, `checkpoint_policy`, `deep_source_policy`, `fallback_policy`:

```sql
with i as (select public.ariel_os_index() as doc)
select jsonb_build_object(
 'write_policy',doc->'write_policy',
 'checkpoint_policy',doc->'checkpoint_policy',
 'deep_source_policy',doc->'deep_source_policy',
 'fallback_policy',doc->'fallback_policy'
) from i;
```

Registra en `SOURCES.md` una etiqueta por entrada: `[VERIFIED]`, `[DECIDED]`, `[PROPOSED]` o `[UNKNOWN]`, con fecha, fuente específica y alcance. Una política antigua puede describir facultades de Beta 3, **no te concede permiso de escritura**.

Para las decisiones de Beta 3, revisa primero solo metadatos:

```sql
select id,topic,title,status,decided_at
from projects.decisions
where project_id='706caeca-9461-47fd-aa07-8a73ca5f36c9'
  and (topic like 'beta4%' or status='current')
order by decided_at desc;
```

Si `status='current'` no coincide con los estados reales, inspecciona el vocabulario antes de declarar ausente una decisión. Consultar también títulos del documento `public.ariel_os_architecture_document('beta4.clean_architecture.notes')` y cargar contenido completo solo de las secciones necesarias. Examinar metadata de esquemas `identity`,`work`,`projects`,`relations`,`communication`,`system_b2`,`admin`, sin copiar cargas sensibles. En Tramo 2, estudiar por qué quedan eventos en `system_b2.ingestion_inbox` (lectura, conteos/errores agregados primero).

## Ejecución de Tramo 1

1. Verifica repositorio, rama `main` y capacidad de push. Crea una rama exclusiva de trabajo (por ejemplo `docs/tramo-1-codex`) a partir de `main` y verifica que esté actualizada; no hagas push directo a `main`. Si falla el acceso o el permiso de rama, informa el bloqueo.
2. Lee CORE v1.0, los contratos vigentes y los tres documentos ya existentes (`SOURCES.md`, `ROADMAP.md`, `HANDOFF.md`). Contrasta su contenido con el estado remoto; edita solo lo necesario, sin alterar el sentido de decisiones aprobadas. Declara pendientes y huecos explícitamente.
3. Ejecuta probe, bootstrap ligero y recuperación selectiva de políticas. Si la conexión falla, registra bloqueo y detente (no inventes fuentes).
4. Actualiza `SOURCES.md`, `ROADMAP.md` y `HANDOFF.md` para reflejar evidencias y conflictos reales.
5. Verifica que ningún cambio afectó Beta 3.
6. Realiza commit y push **a tu rama de trabajo** y registra su SHA en HANDOFF. Prepara revisión/PR antes de integrar a `main`; no fusiones sin revisión/autorización. Nunca declares éxito si no verificaste push.

**No continúes automáticamente al Tramo 2.** Al aproximarte al 70% del contexto, deja de investigar, actualiza documentos, verifica, commit/push y detente; si no puedes medir contexto, checkpoints preventivos.

Al finalizar, comunica repositorio/commit, fuentes verificadas, conflictos, archivos registrados, bloqueos y primera acción exacta del siguiente tramo.