# Tramo 2B — Diagnóstico inicial de ingesta Beta 3 (solo lectura)

**Fecha de inspección:** 2026-11-14, 16:18 UTC para Q01; consultas complementarias en la misma sesión.  
**Proyecto histórico:** Supabase `tfxgsndeaebctdatueox`. **No es un esquema Beta 4.**  
**Estado:** [DECIDED] cierre documental de Tramo 2B aprobado por el propietario el 2026-11-14. [VERIFIED] mediciones agregadas y muestras recientes; [UNKNOWN] fecha exacta de parche y aplicación semántica; [PROPOSED] nueve pruebas para futuras fases. **No constituye prueba funcional ni certificación de Beta 3.**

## 1. Alcance y seguridad de la evidencia

- [VERIFIED] Se consultó metadata de `system_b2` y agregados de `system_b2.ingestion_inbox`, `system_b2.ingestion_materialization_history` y `system_b2.evidence_ingestion_outbox`. Se inspeccionaron **definiciones**, no ejecuciones, de cuatro funciones de ingesta.
- [VERIFIED] Cada consulta agregada se ejecutó dentro de `BEGIN READ ONLY; ... ROLLBACK;`. No se ejecutaron workers, mutaciones, DDL, reintentos, escritura a Projects ni cambios al estado de Beta 3.
- [VERIFIED] No se recuperaron `raw_event`, `identity_hints`, `proposed_materialization`, `materialization`, textos libres de `last_error`, `provenance` ni payloads sensibles; solo conteos, estados, fechas y metadata de funciones.
- [UNKNOWN] Las tablas reflejan un instante, no estabilidad continua ni causa raíz; no confundir `processed` (técnico) con `APPLIED` (resultado semántico Beta 4).

## Contexto operativo aportado por el propietario (2026-11-14)

- **[REPORTED — propietario]** Se aplicó previamente un parche a la ingesta y los eventos nuevos comenzaron a procesarse correctamente. La acumulación de «doscientos y tantos» eventos se originó **antes del parche**; el propietario indica que no se ha realizado rollback.
- **[VERIFIED — medición]** El conteo de 269 eventos en `received`/`needs_interpretation` con `auto_materialize=false` es real para el instante consultado. **No demuestra una falla actual de la versión parchada**. Se conservará como inventario histórico, no como incidente crítico ni trabajo prioritario de remediación.
- **[UNKNOWN]** No se verificaron fecha exacta, commit ni cohortes pre/post-parche; tampoco se ha validado toda la ruta semántica de los eventos nuevos. La afirmación de éxito post-parche se conserva como reporte del propietario, no como prueba independiente.
- **[DECIDED — prioridad]** Enfocar el resto de 2B en el **comportamiento posterior al parche**, contratos de recepción y resultado semántico. No ejecutar rollback ni replays/backfill sobre el legado, ni proponer nuevos parches para 269 entradas históricas sin una necesidad concreta.
- **Precisión técnica:** rollback revierte una versión/cambio; reprocesar registros antiguos sería replay/backfill. La falta de rollback no establece por sí sola si hubo reprocesamiento histórico.

## 2. Volumen y estados exactos — Q01

| processing_status | Eventos | Sin actualización en 24 h | Sin actualización en 7 días |
| --- | ---: | ---: | ---: |
| `needs_interpretation` | 173 | 173 | 168 |
| `received` | 96 | 96 | 96 |
| `processed` | 77 | 76 | 75 |
| `dead_letter` | 8 | 8 | 8 |
| **Total** | **354** | **353** | **347** |

Nota: la suma de obsolescencia de `processed` en estos totales procede de combinación Q01 por `archive_status`: `processed` / `not_required` 63 (62 >24h, 61 >7d) más `processed` / `pending_unlinked` 14 (14,14). En `needs_interpretation`: 118/116 más 55/52 (168 >7d).

- [VERIFIED] `needs_interpretation`: 118 `archive_status=not_required` y 55 `pending`.
- [VERIFIED] `received`: 95 `not_required` y 1 `pending`.
- [VERIFIED] `processed`: 63 `not_required` y 14 `pending_unlinked`.
- [VERIFIED] `dead_letter`: 8 `not_required`.
- [UNKNOWN] En ausencia de contrato de SLA y fecha exacta del parche, la antigüedad del legado **no se interpreta como degradación del pipeline actual**. Investigar esa cola solo si afecta casos de uso actuales o aparecen fallas nuevas post-parche.

## 3. Distribución por dominio — Q02

| Dominio | needs_interpretation | received | processed | dead_letter |
| --- | ---: | ---: | ---: | ---: |
| Work | 171 | 0 | 60 | 0 |
| Therapy | 0 | 79 | 0 | 8 |
| Health | 0 | 15 | 0 | 0 |
| Personal | 1 | 1 | 13 | 0 |
| Projects | 1 | 1 | 4 | 0 |
| **Total** | **173** | **96** | **77** | **8** |

- [VERIFIED] 171/171 eventos Work en `needs_interpretation` tienen `last_error` no vacío; sin leer sus textos.
- [VERIFIED] 172/173 eventos totales `needs_interpretation` tienen `last_error` no vacío.
- [VERIFIED] Los 8 eventos Therapy `dead_letter` contienen `last_error` y tienen al menos cinco intentos.
- [UNKNOWN] `last_error` puede documentar una precondición/interpretación y **no prueba por sí mismo un fallo de infraestructura**.

## 4. Elegibilidad real de worker, intentos y materialización — Q03

- [VERIFIED] Los **269** eventos de `received` (96) + `needs_interpretation` (173) tienen `auto_materialize=false`, `attempts=0`, `claimed_at IS NULL` y `materialized_at IS NULL`.
- [VERIFIED] Los 8 `dead_letter` tienen `auto_materialize=true`, `attempts >=5` y no tienen `materialized_at`.
- [VERIFIED] Los 77 `processed` tienen `attempts=1` y `materialized_at` presente; 56 tienen `auto_materialize=true` y 21 false. Un `claimed_at` nulo en la fotografía no prueba que el evento no haya sido trabajado porque el flujo puede limpiarlo.
- [VERIFIED] La definición inspeccionada de `public.ariel_os_ingest_worker(integer)` selecciona para trabajo automático entradas con `auto_materialize=true` y estado `received`, `failed` reintentable o `processing` con claim vencido, menos de cinco intentos. Por ello **no seleccionaría los 269 pendientes con flag false** según el contrato observado.
- [VERIFIED] `system_b2.ingestion_apply_event(uuid,text)` contempla transición a `needs_interpretation` por ausencia de plan materializable o fallo de preflight y usa `dead_letter` ante agotamiento de reintentos; se inspeccionó el código como metadata, no se ejecutó.
- [UNKNOWN] Estas reglas prueban elegibilidad, no prueban ejecución periódica, activación de cron, ausencia de workers externos, ni intencionalidad del `auto_materialize=false` para cada evento.

## 5. Evidencia histórica de intentos — Q04

| Inbox actual | Estado en historial | Entradas |
| --- | --- | ---: |
| processed | processed | 77 |
| processed | failed | 12 |
| dead_letter | failed | 8 |

- [VERIFIED] `system_b2.ingestion_materialization_history` contiene 97 entradas: 77 `processed`, 20 `failed`, todas vinculadas a un evento existente en inbox.
- [VERIFIED] 12 eventos con `failed` histórico tienen estado actual `processed`: existe al menos **evidencia de recuperación técnica**. Esto no certifica aplicación semántica.
- [VERIFIED] `evidence_ingestion_outbox` registra 27 entradas `archived` en otro flujo; no se asume que sean equivalentes a aplicar los 354 eventos del inbox.

## 6. Scheduler activo, sin prueba de progreso individual — Q06

- [VERIFIED] `cron.job` contiene job 3 `ariel-os-ingestion-worker`, `active=true`, `schedule='10 seconds'`; el comando del job apunta a `public.ariel_os_ingest_worker`. Se consultó la correspondencia como **booleano**, sin volcar el comando.
- [VERIFIED] En `cron.job_run_details` constan **678,240** ejecuciones con `status='succeeded'`, incluyendo **8,619 en las últimas 24 horas** y **60,332 en los últimos siete días**. La ejecución exitosa más reciente en la consulta fue `2026-11-14 16:28:55 UTC`.
- [VERIFIED] El scheduler no estaba detenido en la ventana inspeccionada. Un `succeeded` de cron significa éxito del trabajo programado, **no** que procesó algún evento ni que creó una aplicación semántica.
- [UNKNOWN] Sigue pendiente auditar, sin mutaciones, si existen otros workers, si alguna ruta no materializable dispone de consumidor propio y si la ejecución termina regularmente sin elementos elegibles.

## 7. Contrastes e hipótesis

1. [VERIFIED] C04 persiste: los estados de Beta 3 no equivalen automáticamente a `APPLIED/REJECTED/AWAITING_CONFIRMATION` de Beta 4. `processed` requiere comprobar recibo de dominio antes de afirmar aplicación.
2. [VERIFIED] Hay **269 eventos conservados pero no elegibles para el worker observado**. [REPORTED] El propietario los sitúa antes del parche. Su mera existencia **no demuestra falla del flujo post-parche**; se conservan para referencia, sin priorizar su recuperación.
3. [PROPOSED] H-2B-01: predominio de interpretación Work sin plan/identidad validable. Revisar causas clasificables sin leer payloads sensibles; **no comprobada**.
4. [PROPOSED] H-2B-02: algunos eventos sensibles Therapy/Health pueden estar retenidos deliberadamente por contrato. La definición de `ariel_os_sensitive_ingest_v2` prevé rutas de revisión no materializable. No se verificó que explique todos los 94 `received` sensibles.
5. [PROPOSED] H-2B-03: `dead_letter` Therapy necesita diagnóstico técnico específico y eventual política de recuperación, pero en esta inspección **no se ejecutó ninguna**.
6. [UNKNOWN] Cron, rutas alternativas del worker, resultados de dominio, garantías de idempotencia y cadencia de procesamiento. No inferir «worker caído» por cola acumulada.

## 8. Consultas reproducibles de solo lectura (sin payloads)

**Q01 — estados y antigüedad**

```sql
BEGIN READ ONLY;
SELECT processing_status, archive_status, count(*) AS n,
       count(*) FILTER (WHERE updated_at < now()-interval '24 hours') AS older_24h,
       count(*) FILTER (WHERE updated_at < now()-interval '7 days') AS older_7d
FROM system_b2.ingestion_inbox GROUP BY processing_status,archive_status;
ROLLBACK;
```

**Q02 — dominios / errores presentes, no contenido de error**

```sql
BEGIN READ ONLY;
SELECT domain_hint,processing_status,count(*) AS n,
       count(*) FILTER (WHERE last_error IS NOT NULL AND btrim(last_error)<>'') AS error_present
FROM system_b2.ingestion_inbox GROUP BY domain_hint,processing_status;
ROLLBACK;
```

**Q03 — elegibilidad, intentos y materialización**

```sql
BEGIN READ ONLY;
SELECT processing_status,auto_materialize,count(*) AS n,
       count(*) FILTER (WHERE attempts=0) AS zero_attempts,
       count(*) FILTER (WHERE attempts>=5) AS exhausted_attempts,
       count(*) FILTER (WHERE materialized_at IS NOT NULL) AS materialization_timestamps
FROM system_b2.ingestion_inbox GROUP BY processing_status,auto_materialize;
ROLLBACK;
```

**Q04 — intentos registrados y estado actual**

```sql
BEGIN READ ONLY;
SELECT i.processing_status,h.status,count(*) AS entries
FROM system_b2.ingestion_materialization_history h
JOIN system_b2.ingestion_inbox i ON i.event_id=h.event_id
GROUP BY i.processing_status,h.status;
ROLLBACK;
```

**Q06 — scheduler y actividad, sin leer comandos ni mensajes de ejecución**

```sql
BEGIN READ ONLY;
SELECT j.jobid,j.jobname,j.schedule,j.active,
       (j.command ILIKE '%ariel_os_ingest_worker%') AS targets_public_worker
FROM cron.job j WHERE j.jobname='ariel-os-ingestion-worker';
SELECT r.status,count(*) AS runs,max(r.start_time) AS latest_start,
       count(*) FILTER (WHERE r.start_time >= now()-interval '24 hours') AS last_24h
FROM cron.job_run_details r JOIN cron.job j ON j.jobid=r.jobid
WHERE j.jobname='ariel-os-ingestion-worker'
GROUP BY r.status;
ROLLBACK;
```

**Q05 — inspección de contratos, no ejecución de funciones**

```sql
BEGIN READ ONLY;
SELECT n.nspname,p.proname,pg_get_function_identity_arguments(p.oid)
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE (n.nspname='public' OR n.nspname='system_b2')
  AND (p.proname ILIKE '%ingest%' OR p.proname ILIKE '%worker%');
ROLLBACK;
```

## 9. Evidencia de flujo reciente y límites de identificación del parche — Q07/Q08

**Fuente:** migrations metadata de Supabase y agregados de `system_b2.ingestion_inbox` / `ingestion_materialization_history`. Consultas solo lectura, 2026-11-14.

- [VERIFIED] Migraciones históricas relevantes incluyen `20261021201032_work_ingest_v2_mark_verified_active_default`, `20261106055716_beta3_work_ingest_v2_identity_precheck_receipt_and_attention_v1` y `20261113223443_beta3_observer_sensitive_ingest_v2_contract_gateway`. Son **hitos candidatos**, no prueba de que alguno sea el «parche» concreto referido por el propietario. No se confirmó fecha exacta ni despliegue asociado a su comentario.
- [VERIFIED] Desde `2026-11-06 00:00 UTC` hay 23 entradas nuevas observadas: 21 Work `work-ingest-v2` en `needs_interpretation` con `auto_materialize=false`, 1 Projects `processed` materializado el 10 de noviembre y 1 Personal `observer-sensitive-ingest-v2` `processed` materializado el 13 de noviembre.
- [VERIFIED] En los últimos siete días de la consulta, 7 entradas (5 Work esperando interpretación, 2 procesadas en Projects/Personal); no hay `dead_letter` nuevo en ese intervalo.
- [VERIFIED] También se observan materializaciones técnicas `work-ingest-v2` el 23 de octubre (4 entradas) y el 4 de noviembre (1). Esto muestra que el flujo ha procesado eventos después de activaciones de Work, sin probar comportamiento uniforme para todos los tipos.
- [VERIFIED] Los 2 eventos procesados posteriores al 6 de noviembre tienen historial `processed` y `materialized_at`, pero las claves `status` y `stage` del `result` no corresponden a los recibos semánticos Beta 4 esperados. **No se acredita `APPLIED` por ese dato**.
- [UNKNOWN] Los 21 Work con `needs_interpretation` podrían representar retenciones válidas de contrato (p. ej., identidad/plan pendiente) o limitaciones de procesamiento; **no se puede afirmar fallo del parche** sin saber a qué fecha y flujo específico alude el propietario. No convertirlos en backlog urgente, ni mezclarlos sin cohortes comprobadas.
- [PROPOSED] Cerrar la investigación de 2B con una matriz de evidencias por flujo/contrato: captura, clasificación, elegibilidad, materialización técnica, resultado semántico y corrección. Usar escenarios sintéticos en Beta 4 y no reejecutar eventos reales de Beta 3.

**Q07 — estado por cohorte técnica (el corte temporal NO identifica el parche)**

```sql
BEGIN READ ONLY;
SELECT domain_hint,contract_version,processing_status,
       COUNT(*) AS n,
       COUNT(*) FILTER (WHERE materialized_at IS NOT NULL) AS materialized
FROM system_b2.ingestion_inbox
WHERE created_at >= timestamptz '2026-11-06 00:00+00'
GROUP BY domain_hint,contract_version,processing_status;
ROLLBACK;
```

**Q08 — resumen de entrada reciente**

```sql
BEGIN READ ONLY;
SELECT COUNT(*) AS total,
       COUNT(*) FILTER (WHERE processing_status='processed') AS processed,
       COUNT(*) FILTER (WHERE processing_status='needs_interpretation') AS needs_interpretation,
       COUNT(*) FILTER (WHERE processing_status='dead_letter') AS dead_letter
FROM system_b2.ingestion_inbox WHERE created_at >= now()-interval '7 days';
ROLLBACK;
```

## 10. Próxima investigación y límites

- [PROPOSED] Identificar fecha y versión exacta del parche si existe evidencia de despliegue disponible, **sin convertirlo en bloqueo administrativo**. Comparar solo cohortes cuya interpretación sea viable; no asumir que las migraciones candidatas equivalen al parche.
- [PROPOSED] Validar en solo lectura las señales de aceptación, aplicación semántica y errores de entradas nuevas, sin acceder a payloads sensibles ni activar jobs.
- [DECIDED] Mantener los 269 registros anteriores al parche como contexto histórico; no invertir esfuerzo en resolverlos retrospectivamente mientras no haya una necesidad operativa o evidencia de regresión actual.
- [DECIDED] El propietario autorizó el cierre documental de 2B con los límites anteriores. **No** iniciar 2C, 2E, Tramo 3 ni recuperaciones sin autorización específica posterior.

## 11. Criterios de aceptación propuestos para Beta 4 (NO PROBADOS)

Esta lista **no cambia** Beta 3 y no autoriza implementar/migrar. Traduce lo observado en objetivos comprobables para el futuro runtime, sin asumir la fecha exacta del parche histórico.

| Escenario sintético futuro | Comportamiento exigido | Evidencia de prueba |
| --- | --- | --- |
| Entrada autorizada con identidad desconocida | Acuse de captura duradera e idempotente; interpretación pendiente, sin perder el evento ni inventar entidad | Conteo de un evento y transición explícita |
| Entrada válida con objetivo inequívoco | Aplicación por dominio y recibo semántico verificable `APPLIED`; una repetición no duplica el efecto | Estado, versión, recibo de dominio y recuento de efectos |
| Entrada que exige decisión humana | `AWAITING_CONFIRMATION` con pendiente visible y reutilizable; no tratar `received` como resultado final | Identificador estable de pendiente y reanudación posterior |
| Evento rechazado semánticamente | `REJECTED` con motivo permitido; no convertir error técnico en rechazo | Ausencia de efecto y causa auditable |
| Worker/sistema falla durante materialización | Registro pendiente recuperable, reintentos acotados y señal operativa si se agotan | Inyección sintética de falla, estado técnico diferenciado |
| `auto_materialize=false` intencional | Retención con razón/revisión explícita o contrato de cola; no inferir fallo del worker | Consulta contextual autorizada de ruta de atención |
| Corrección posterior | Nueva interpretación con procedencia sin sobrescribir la fuente ni reescribir historia ajena | Dos versiones y restauración del estado actual |
| Agente sin permiso | Sin acceso ni efecto, incluida exposición indirecta por índices, logs y resúmenes | Prueba de aislamiento de lectura/ingesta |
| Evento multidominio | Descomposición y resultados independientes por dominio, sin «éxito global» por éxito parcial | Recibos independientes y conservación del evento inicial |

**Cierre de 2B autorizado por el propietario:** este diagnóstico documenta actividad observada, legado histórico, señales técnicas recientes y vacíos de evidencia. No se requiere certificar retrospectivamente los 269 eventos antiguos, ni la fecha exacta del parche, para cerrar este **alcance documental**. Se conservarán nueve pruebas sintéticas como criterios para diseño e implementación posteriores; **ninguno está marcado PASS ni fue ejecutado**. Este cierre no aprueba SQL, migraciones, despliegue ni el inicio de un nuevo tramo.
