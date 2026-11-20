# Auditoría integral F0–F5 — dictamen para ingresar información real

> **ACTUALIZACIÓN POSTERIOR — 2026-11-20 UTC:** Los hallazgos **P0-B y P0-C descritos abajo fueron corregidos y comprobados en el piloto sintético** por [PR #26](https://github.com/Seyllc/ariel-os-beta4/pull/26) y migración alojada `20261120105059_beta4_p0_f4_f5_scope_and_semantic_receipts`: cierre F4 con coincidencia obligatoria de sitio/unidad/equipo y consulta `work.pilot_operational_receipts` que distingue éxito técnico de rechazo semántico por versión. [CI F0–F5 + negativas PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44722502012) y [evidencia alojada](https://github.com/Seyllc/ariel-os-beta4/blob/main/docs/beta4/evidence/2026-11-20-p0-f4-f5-hardening-hosted.md). Este informe conserva las observaciones originales como evidencia de auditoría **en la fecha en que se emitieron**. **El dictamen NO GO para información real permanece**: la captura/procesamiento real, corrección canónica de Identity, controles de privacidad y otros requisitos no están resueltos. La validación F4 es por alcance de etiquetas normalizadas y no demuestra una identidad real verificada.

**Fecha de revisión:** 2026-11-20 UTC. **Resultado:** **NO GO** para operación con datos reales. **GO** para continuar el piloto sintético en el proyecto aislado de Beta 4.

## Alcance, fuentes y reproducibilidad

- Repositorio: `Seyllc/ariel-os-beta4` **público** (`private=false`), rama `main`, commit auditado `3b0380199cddd1f15f0958bdac1991f7808a02ff`.
- Proyecto **Ariel OS Beta 4** Supabase `lgobfwjdtdnbwcarnlil`, estado `ACTIVE_HEALTHY`, PostgreSQL 17.12, región us-east-2. **Beta 3 no se consultó ni modificó.**
- Migraciones alojadas: ocho, desde `20261119225009_beta4_f0_foundation_capture_pilot` hasta `20261120091713_beta4_f5_claim_corrections_disputes_pilot`.
- [Suite F0–F5 PostgreSQL 17 PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44710157239), ejecutada sobre el HEAD F5 final antes del merge. [PR #24 fusionada](https://github.com/Seyllc/ariel-os-beta4/pull/24).
- Auditoría **solo de lectura**, sin nuevos datos, migraciones, tareas operativas ni modificaciones de Supabase durante esta revisión. Se verificaron catálogos de PostgreSQL, estados, restricciones/FK, triggers, permisos, RLS, funciones y fuentes SQL en `main`.

## Verificaciones positivas

| Área | Resultado auditado |
|---|---|
| Fundación F0 | Captura persistente, integridad de origen, reintentos idempotentes y triggers de inmutabilidad presentes. Función interna en servidor, sin grants a roles públicos. |
| Identity F1 | Tablas sintéticas explícitas de site/unit/equipment y referencias de Work. |
| Cola F2 | Estados técnicos y reintentos en backend; 11 `DONE`, 1 `INCIDENT` de una prueba negativa intencional y 2 `WAITING_INTERPRETATION`. |
| Interpretaciones F3 | Versiones inmutables, interoperabilidad real probada con Claude y ChatGPT, y procedencia exacta `source_interpretation_id`. |
| Seguimiento F4 | Pendientes y cierres como filas inmutables enlazadas a eventos distintos, consulta OPEN/RESOLVED, reintento del mismo cierre devuelve DUPLICATE. |
| Correcciones F5 | Proyección derivada CORRECTED/DISPUTED y evidencia histórica inmutable; se rechaza corrección desactualizada. |
| Volumen actual | **14 eventos, 14 sintéticos**; 9 interpretaciones; 11 claims de Work; 3 pendientes, 1 cerrado; 2 revisiones aceptadas y 1 rechazo de prueba registrado; 0 fallos de dispatcher de pendientes. |
| Integridad referencial | Cinco comprobaciones de fuentes/revisiones/cierres sin referencias ausentes ni IDs de evento de interpretación cruzados. |
| Triggers | Triggers de captura, inmutabilidad, interpretaciones, pendientes, resolución y corrección existentes y habilitados. |
| Exposición | Once tablas internas con `RLS enabled=true`, `FORCE RLS=true`, cero políticas públicas; sin privilegios de `anon`/`authenticated` para las funciones consultadas, sin `USAGE` de estos roles sobre `work`. |
| Advisors Supabase | Seguridad: 11 avisos INFO `rls_enabled_no_policy` coherentes con tablas privadas intencionalmente cerradas; no hallazgos más graves informados. Salud: 0 avisos. Performance: cinco FK sin índice de cobertura y cuatro índices no utilizados; revisar cuando haya volumen real. |

## Bloqueos previos a usar datos reales

### P0-A — No existe un contrato operativo end-to-end para datos reales

La implementación está marcada y programada como **piloto sintético**. La captura `foundation.capture_event_internal` puede almacenar un envelope no sintético bajo una conexión administrativa; **pero** el procesador F2 no aplica eventos reales y F1/F3/F4/F5 requieren pruebas sintéticas y entidades piloto. No es correcto “arreglarlo” cambiando `synthetic:false` a `true`: falsearía procedencia. No hay interfaz/gateway formal para conectar la conversación natural al ciclo de trabajo real, ni un esquema de trabajos/propiedades canónicos preparado para recibirlo. Las funciones `public.ariel_os_probe()` y `public.ariel_os_index()` **no existen en este proyecto Beta 4**, así que el contrato de arranque del runtime que usa Ariel OS en otros entornos no está implementado aquí.

**Criterio de salida:** entrada conversacional real → captura duradera del texto/foto/dictado → procesamiento o estado pendiente honesto → entidad correcta o identidad sin resolver → Work real → consulta transversal por agentes, con pruebas de negativa/sin pérdida. Mantener acceso privado a la base. No exigir identificación individual por proveedor.

### P0-B — El estado técnico oculta fallos semánticos de Work

**Defecto confirmado en datos alojados:** el evento `f5-faro-azul-stale-correction-20261120-001` figura `foundation.event_processing.technical_state='DONE'` y tiene un `work.pilot_claim` de F3, pero `work.pilot_claim_review` no contiene su revisión y `work.pilot_claim_review_failure` registra `SQLSTATE 23505` (“Stale or incorrect expected current correction”). Así, `DONE` es cierto para la captura/proyección técnica, **pero no** para la aplicación de su corrección. Un consumidor que consulte solo DONE reportaría éxito falso.

**Criterio de salida:** resultado por operación/interpretación (por ejemplo `RECORDED`, `APPLIED`, `REJECTED`, `WAITING_IDENTITY`, `INCIDENT`) con consulta combinada y separación inequívoca entre entrega técnica y efecto de dominio. Prueba explícita del caso Work-claim creado + revisión fallida.

### P0-C — F4 puede cerrar un pendiente usando evidencia de otro equipo

**Defecto de validación identificado por lectura estática de SQL:** `work.pilot_resolve_pending(p_pending_id,p_resolution_interpretation_id)`, en `experiments/f4/pending_followups.sql`, exige un evento sintético distinto, `domain=work`, y un `resolved_pending_ids` que contiene el UUID. **No compara** el sitio, unidad y equipo de la interpretación de cierre con el origen del pendiente. Si se enlaza explícitamente un UUID equivocado, un evento sobre otra propiedad puede cerrar una tarea ajena. Los tests actuales no cubren ese caso cruzado. No se ejecutó un cierre incorrecto contra el Supabase alojado.

**Criterio de salida:** validación de alcance por identidad canónica o comprobación de relación explícita autorizada, no solamente UUID; caso negativo cross-property/cross-unit en CI y confirmación alojada sintética.

### P0-D — Repositorio GitHub público: prohibido copiar datos reales a Git

La API de GitHub confirma `Seyllc/ariel-os-beta4` **público**. Por tanto, ninguna evidencia/PR/fixture/log/artifact puede incorporar textos reales de inquilinos, fotografías, órdenes, datos de propiedades privadas, teléfonos o información sensible. En contraste, los registros de origen deberán conservarse exclusivamente en el almacén privado autorizado y con un contrato claro de acceso/retención/backup.

**Criterio de salida:** separación documentada y probada entre ejemplos sintéticos publicables y datos reales privados; revisión de volcados de CI/artifacts, logs y plantillas de diagnóstico. No es necesario hacer privado el repositorio de código si no se publican datos reales.

## Brechas importantes que deben abordarse en el mismo endurecimiento

1. **P1-1 — Doble representación de historial vs estado vigente.** `work.pilot_history(...)` de F1 devuelve todas las claims históricas, incluidas afirmaciones corregidas e incluso claims asociados a revisiones fallidas. `work.pilot_current_claims(...)` de F5 calcula un estado distinto y solo devuelve claims con Identity completa. No existe todavía un contrato de lectura único que indique a cualquier agente cuál debe usar como resumen operativo y cuál como auditoría histórica. Se requiere consulta que devuelva el estado vigente y las excepciones, y permita abrir su trazabilidad.
2. **P1-2 — Pendientes repetidos entre eventos.** `work.pilot_pending` deduplica por `(source_event_id,pending_key)`, lo cual protege contra replay. Dos eventos diferentes de Faro Azul tienen `verify_airflow` abierto/cerrado de forma independiente. No fusionar automáticamente: se requiere asociación explícita y comprobable de la *misma tarea*, o mantenerlos como eventos distintos.
3. **P1-3 — Revisión de Identity y alcance de F5.** F5 corrige acciones de una claim cuyo site/unit/equipment ya están vinculados. No puede corregir una atribución de propiedad/unidad/equipo equivocada. Antes del uso real, agregar resolución/corrección de identidad con evidencia y auditoría.
4. **P1-4 — Recuperación de fallos semánticos.** `work.pilot_reconcile_claim_reviews` excluye interpretaciones que ya tienen `pilot_claim_review_failure`, de modo que un fallo transitorio no se recupera con este barrido sin intervención. Debe distinguirse un rechazo permanente de un error reintentable, conservar diagnóstico e implementar reintentos seguros.
5. **P1-5 — CI después de fusionar.** Los nueve workflows de GitHub son de `pull_request` y `workflow_dispatch`. Los runs verdes F0–F5 se ejecutaron sobre los commits PR, pero la consulta de GitHub Actions filtrada a `branch=main` no devolvió runs. Añadir comprobación post-merge/por `push` para detectar divergencia real de `main`.
6. **P1-6 — Consultas sin paginación y rutinas por lote.** `work.pilot_pending_list` y `work.pilot_current_claims` imponen `LIMIT 200` sin cursor/offset. Rutinas de retry/reconcile tienen lotes acotados y no hay un servicio operacional/scheduler confirmado para vaciar continuamente backlog. Se requieren paginación estable, paged reconciliation, visibilidad de colas y alertas operativas.
7. **P1-7 — Apertura real desde conversación.** Que Claude y ChatGPT hayan podido realizar SELECT/INSERT mediante conectores existentes demuestra interoperabilidad **manual**, no que cada mensaje de voz/foto se capture automáticamente sin pedir instrucciones explícitas. El flujo de ingestión de usuario real debe verificarse con pruebas instrumentadas.

## Fallos intencionales y no-fallos

- **No es incidente nuevo:** un `INCIDENT` F2 procede del caso sintético deliberadamente inválido `synthetic-beta4-f2r-incident-20261119`. El rechazo F5 de `f5-faro-azul-stale-correction-20261120-001` también es una prueba negativa intencional; su presencia ayuda a detectar la brecha de estados descrita.
- Los avisos informativos `rls_enabled_no_policy` **no** significan que las tablas estén expuestas: el objetivo es que los roles de Data API no vean estos datos. No se debe dar acceso a `anon` solo para silenciar la advertencia.
- La **identificación individual de agentes no es requisito** por decisión del propietario. La autorización a datos es una cuestión distinta: las conexiones deben estar concedidas.
- El PR histórico [#11](https://github.com/Seyllc/ariel-os-beta4/pull/11) permanece abierto como trabajo distinto y `NOT RUN`; no forma parte de F0–F5 fusionado y no se aprobó para producción.

## Dictamen y plan mínimo

**NO GO** para datos reales. La arquitectura de conservación de evidencia muestra buen resultado de laboratorio, pero no debe confundirse un pipeline sintético verificado con un runtime de mantenimiento listo para uso cotidiano.

**Orden recomendado:**
1. Bloquear falsos cierres: **P0-C (F4 validación de alcance)** y **P0-B (estado semántico por aplicación)**, con regresiones negativas.
2. Establecer **consulta operativa única** de estado vigente, errores y pendientes; resolver el hueco de Identity y la deduplicación *explícita* entre eventos, sin borrar versiones.
3. Diseñar y probar **capture-first para datos reales** mediante permisos de conexión apropiados, separación de Git público y datos privados, y continuidad multiagente. No añadir verificación del proveedor de IA.
4. Añadir CI de `main`, reintentos y paginación, y ejecutar una prueba E2E restringida con datos reales solo tras autorizar el corte de entorno.

**Este documento es una auditoría documental y de solo lectura; no efectúa ni autoriza cambio operativo de esquema, acceso o datos.**
