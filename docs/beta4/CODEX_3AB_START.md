# CODEX — Tramo 3AB: ciclo mínimo de vida del evento (PREPARADO; NO EJECUTAR)


> **Actualización posterior a PR #10 (2026-11-17):** el propietario **autorizó desarrollar y publicar únicamente el código sintético de 3AB** en rama/PR aparte. 3A fue fusionado en `c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50` por autorización expresa, **aunque B4-D13 sigue sin pruebas ejecutadas**. Los bloqueos de ejecución del brief histórico siguen vigentes **para aplicar SQL, probar, desplegar o fusionar**, no impiden preparar código sin ejecutarlo. Véase [contrato borrador de 3AB](INTEGRATION_3AB_DRAFT.md). Todos los T3AB/T2C de 3AB permanecen **NOT RUN**.


**Fecha:** 2026-11-14 · **Estado:** [PREPARED] · **Autorización:** PENDIENTE.
**Dependencia:** Tramo **3A — Foundation + Identity**, verificado con pruebas ejecutadas, revisado e integrado a `main` por decisión explícita del propietario.
**Documentos rectores:** `CORE.md`, `AGENTS.md`, `DECISIONS.md`, `FUNCTIONAL_REQUIREMENTS.md` (especialmente FR-ING/FR-ID/FR-AUT/FR-CON), `ARCHITECTURE.md`, `IDENTITY_2C.md`, `CODEX_3A_START.md`, `ROADMAP.md`, `SOURCES.md`, `HANDOFF.md`.

> **GATE:** la aprobación de la separación 3A/3AB **no autoriza ejecutar 3AB**. Antes de ejecutar, exigir autorización expresa del propietario sobre 3AB y el ambiente aislado, además de la prueba de que 3A está integrado. No desarrollar en la rama de 3A, no adelantar 3B ni hacer push a `main`.

## 0. Inicio posterior a autorización: inspección y alcance

1. Comprobar la PR y el SHA de integración **reales** de 3A en `main`. Si 3A no está integrado o carece de evidencias de seguridad/idempotencia esenciales, **no iniciar 3AB**. No reutilizar un SHA histórico de estas instrucciones como HEAD actual.
2. Crear una rama independiente `impl/tramo-3ab-event-lifecycle-<fecha>` desde `main` verificado. Inspeccionar `git status` y los contratos públicos de 3A; **consumirlos**, no duplicar Foundation/Identity.
3. **Consulta opcional, solo lectura, sobre Beta 3** para contextualizar los eventos Work en `needs_interpretation`: si el propietario autoriza expresamente el acceso del Paso 0, usar exclusivamente `BEGIN READ ONLY ... ROLLBACK` y **columnas estructuradas verificadas**, sin leer `last_error` en texto libre ni payloads. Separar fechas anterior/posterior a 2026-11-06 solo como **corte exploratorio, NO fecha comprobada del parche**. Categorías con conteos y SQL exacto en `docs/beta4/evidence/`. Si faltan columnas suficientes, clasificar `[UNKNOWN]` y **continuar**, salvo conflicto concreto de seguridad/contrato. No reabrir el backlog histórico ni reprocesar registros. Sin permiso separado, **omitir la consulta** y continuar exclusivamente con fixtures sintéticos.
4. Verificar el destino de pruebas (preferencia acordable: PostgreSQL 17 en contenedor local aislado, sin datos reales, ni conexiones ni credenciales de Beta 3). Comprobar Docker/CLI y aislamiento. Si no existe ambiente seguro/autorizado, detenerse; no crear Supabase Cloud ni usar producción.
5. No comenzar nada que contradiga los límites de CORE o los contratos integrados de 3A. No tratar permisos de agente como potestad para autoautorizar.

## 1. Objetivo verificable

Demostrar con **un evento Work sintético** que: se conserva con procedencia, mantiene identidad/correlación, espera si su unidad es desconocida, acepta una decisión auténtica y revalida, luego produce **un único efecto** correcto en un **adaptador Work sintético**, o bien un rechazo semántico legítimo o un incidente técnico recuperable. Debe distinguir **estados técnicos** de **resultados semánticos**.

### Dentro de 3AB

- Registro durable e idempotente de evento sintético con clave, procedencia, correlación, tipo, estado y fecha.
- Estados técnicos transitorios explícitos (p.ej. `RECEIVED`, `PROCESSING`, `RETRYING`), versionados cuando proceda.
- Tres resultados semánticos de dominio `APPLIED / REJECTED / AWAITING_CONFIRMATION`; ante error técnico sin resolver, estado semántico **pendiente**, nunca `REJECTED` inventado.
- Reutilizar `foundation.evaluate` y `identity.resolve/propose/confirm_or_execute` integrados en 3A. Confirmación en el harness de pruebas mediante decisión válida de autoridad simulada y revalidación de identidad/permisos/precondiciones en punto de efecto.
- **Adaptador Work mínimo de pruebas**, distinto de Work real; no crear esquema Work productivo, cobros ni tareas.
- Dedupe/reintentos acotados/recuperación, watchdog **invocable manualmente en pruebas** con umbral parametrizable [PROPOSED] (no cron productivo), incidente operacional visible tras agotamiento con causa estructurada, intentos, responsabilidad y ruta de recuperación.
- Recibos **independientes**: Identity local, adaptador Work y resultado semántico del evento; no atribuir `APPLIED` del evento al mero `IDENTITY_APPLIED`.

### Excluido

3B (continuidad real entre agentes/clientes), FR-ROUTE completo, FR-RETRIEVAL, bandeja compartida completa, motor Work productivo, scheduler productivo, 2E/Relations, dominios sensibles, GPS, migración histórica, datos reales, producción, cloud automático y escrituras a Beta 3/SSPM-OS.

## 2. Pruebas de 3AB (EJECUTAR, no solo escribir)

**T2C:** ejecutar `T2C-16` y `T2C-17` sobre recepción/fallo, e integrar con resultados verificados de 3A; dejar `T2C-18` y `T2C-19` **para 3B**.

| ID | Evento sintético | Resultado obligatorio |
| --- | --- | --- |
| T3AB-01 | Referencia a unidad desconocida bajo edificio confirmado | `AWAITING_CONFIRMATION`, evento durable, cero atribución a hermano/padre |
| T3AB-02 | Confirmación legítima + revalidación | Evento `APPLIED` una vez; recibo Identity independiente del efecto Work sintético |
| T3AB-03 | Confirmación o aplicación repetida/concurrente | **Un efecto total**, mismo recibo idempotente |
| T3AB-04 | `701C` sin sitio inequívoco | Sin creación ni atribución automática |
| T3AB-05 | Error técnico inyectado y agotamiento | Intentos acotados, incidente visible, semántico pendiente, **no `REJECTED`** |
| T3AB-06 | Evento abandonado en estado transitorio | Watchdog parametrizado lo detecta y expone su ruta de atención |
| T3AB-07 | Política revocada después de propuesta | La reanudación rechaza el efecto sin potestades nuevas; no confundir denegación técnica con rechazo semántico |
| T3AB-08 | Agente intenta aprobar su propia política | Sin concesión ni mutación |
| T3AB-09 | Evento semánticamente inválido irreversible | `REJECTED` legítimo con motivo y sin efectos |
| T3AB-10 | Dos eventos distintos, misma propuesta Identity | Dos referencias de evento, una propuesta; cada evento con resultado propio |
| T3AB-11 | Persistencia falla antes de recepción | Sin recibo `RECEIVED` falsamente exitoso |
| T3AB-12 | Actor sin permiso intenta descubrir identidad restringida a través de eventos, contadores o errores | Respuesta neutra, sin existencia/payload ni fuga lateral |

**Clasificación de cada prueba:** `PASS` solo con comando, aserciones, salida **real**, versión/entorno y commit; `FAIL`, `BLOCKED`, `NOT RUN` cuando corresponda. Si el entorno es PostgreSQL puro, la integración Supabase Auth/Data API se marca `NOT RUN` o `BLOCKED`, no `PASS`.

## 3. Hitos de Codex 3AB

1. Preflight de autorización, Git/3A y entorno sin riesgo.
2. Persistencia sintética + estado técnico/semántico separados.
3. Continuidad con contrato 3A, confirmación/revalidación y recibos independientes.
4. Idempotencia, watchdog, fallos/reintentos e incidentes.
5. Tests de seguridad/concurrencia/fallos; evidencia, SQL versionado, `SOURCES`/`ROADMAP`/`HANDOFF` en rama y PR para revisión **sin merge**.

Checkpoints verificables al concluir cada hito y al acercarse a límites de contexto cuando el entorno lo permita; no inventar métricas de cuota.

## 4. Condiciones de parada y cierre

**Detenerse** ante: ausencia de autorización/entorno, 3A sin integración/pruebas esenciales, fuga de información, permisos incorrectos, destino Beta 3/producción, conflicto con CORE/FR/2C o inseguridad transaccional. Reportar el fallo, conservar evidencia segura y pedir resolución.

**Entrega:** esquema/migraciones y tests reproducibles en rama propia, resultados individualizados `PASS/FAIL/BLOCKED/NOT RUN`, registros de incidentes sintéticos, pruebas de autorización/revalidación y PR no fusionada. Al terminar **NO iniciar 3B**.

**Estado de este archivo:** preparado y sujeto a posterior autorización. **No es código ni prueba ejecutada**.