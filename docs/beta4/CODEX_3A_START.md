# CODEX — Tramo 3A: Foundation + Identity (IMPLEMENTADO; REVISIÓN PENDIENTE)

**Preparado:** 2026-11-14 · **Actualizado:** 2026-11-17 · **Estado:** M1–M4 entregados para revisión en [PR #10](https://github.com/Seyllc/ariel-os-beta4/pull/10), misma rama, sin merge.
**Autorización:** solo 3A local/sintético, vigente y reafirmada. Docker/PostgreSQL 17.12 comprobados; bloqueo original resuelto. Suite final: 23 PASS y 5 PARTIAL por eventos fuera de 3A, sin FAIL/BLOCKED. [Resultados](evidence/2026-11-17-tramo3a-results.md), [contrato v1](INTEGRATION_3A_V1.md), HANDOFF actualizado. **No reiniciar la implementación ni pasar a 3AB/3B; siguiente paso: revisión del propietario.** Las condiciones siguientes conservan el alcance aprobado.
**Decisión del propietario:** dividir Tramo 3 en **3A (Foundation + Identity)** → **3AB (Event Lifecycle)** → **3B (integración entre agentes)**. Son **unidades independientes** con ramas, pruebas, revisión y autorización separadas.
**Autoridades:** `CORE.md`, `AGENTS.md`, `DECISIONS.md`, `FUNCTIONAL_REQUIREMENTS.md` (FR-AUT/FR-ID/FR-CON), `ARCHITECTURE.md`, `IDENTITY_2C.md`, `ROADMAP.md`, `SOURCES.md`, `HANDOFF.md`.

> **Gate obligatorio:** esta preparación documental y la aprobación de separar 3A/3AB **no autorizan ejecución**. Codex solo podrá crear infraestructura o ejecutar SQL tras la autorización **expresa de 3A y del entorno aislado** por el propietario. Sin ella, inspeccionar documentación y detenerse. **NO implementar ciclo de eventos en 3A**; ese trabajo pertenece a [3AB](CODEX_3AB_START.md).

## 0. Instrucción de arranque posterior a autorización

1. Recuperar `main` actual y verificar HEAD remoto, `git status`, ramas y trabajo no publicado. **No** asumir que un SHA histórico sigue siendo HEAD ni reabrir 1/2A/2B/2C. Crear rama de implementación `impl/tramo-3a-foundation-identity-<fecha>` desde `main` verificado.
2. Leer CORE → AGENTS → DECISIONS → FUNCTIONAL_REQUIREMENTS → ARCHITECTURE → IDENTITY_2C → este archivo → ROADMAP/SOURCES/HANDOFF. El contrato 2C manda en discrepancias específicas; las decisiones rectoras tienen prioridad.
3. Verificar autorización expresa de **ejecución de 3A** y destino de pruebas. No inferirla de la presencia de este documento, de una PR fusionada o de permisos históricos.
4. **Entorno propuesto:** PostgreSQL **17 local en contenedor**, aislado y con fixtures 100 % sintéticos; confirmarlo con el propietario al autorizar 3A. Verificar Docker/CLI, versión, conectividad y ausencia de credenciales/proyectos reales. Si no está disponible, detenerse y proponer una alternativa **aislada**, nunca usar Beta 3 ni crear nube por defecto.
5. Consultar documentación actual de PostgreSQL/Supabase y `--help` de herramientas reales antes de elegir comandos. No asumir que PostgreSQL puro prueba Supabase Auth/Data API; dejar esos elementos `NOT RUN` hasta integraciones posteriores.
6. **No usar Supabase Beta 3 `tfxgsndeaebctdatueox` ni `Seyllc/SSPM-OS`** en este tramo: sin consultas, extracciones, mutaciones, migraciones ni replay. La consulta read-only opcional sobre ingesta histórica pertenece a 3AB **solo si se autoriza específicamente**.

## 1. Objetivo y límite de 3A

Construir y demostrar el **módulo mínimo ejecutable de Foundation + Identity**, capaz de autenticar/reconocer un actor en el servidor, evaluar capacidades vigentes dentro de un ámbito definido, resolver referentes canónicos, gestionar alias contextuales, deduplicar propuestas compartidas y aplicar **cambios de identidad** autorizados sin doble efecto. Entregar interfaz estable/versionada para que 3AB la consuma.

**Sí construir:**
- **Foundation:** actor confiable distinto de un referente de Identity; evaluación de política B+ por actor autenticado, dominio, operación, finalidad, contexto, vigencia y versión; concesión/revocación con procedencia verificable del propietario; reevaluación en punto de efecto; auditoría mínima.
- **Identity:** entidad canónica, alias contextualizado sin unicidad global, resolución `RESOLVED/AMBIGUOUS/UNKNOWN_PROPERTY/UNKNOWN_UNIT_OF_KNOWN_BUILDING/NO_REFERENCE` y respuesta neutra para acceso restringido.
- **Propuestas:** `OPEN/AUTHORIZED/APPLIED/REJECTED/SUPERSEDED` o estados locales equivalentes justificados. Diferenciar intención compartida (`proposal_key`), clave idempotente de solicitud y vínculo de `proposal_id × source_event_id`. Dos referencias **sintéticas** distintas pueden vincularse a una propuesta sin ingesta real.
- **Cambios de identidad:** `foundation.evaluate` separado de `identity.resolve/propose/confirm_or_execute/correct_alias`; `decision_ref` debe validarse en su autoridad, no confiar en el cliente. Una propuesta autorizada aún puede estar **sin aplicar**. Recibos locales `IDENTITY_APPLIED/PENDING/DENIED`, nunca recibos de evento Work.
- **Contexto Work de prueba:** adaptador **read-only y sintético** que indica estructura sitio/edificio/unidad y permite variar precondiciones; Identity no crea ni modifica trabajos ni atributos estructurales de Work.
- **Versionado y pruebas:** SQL versionado y pruebas reproducibles solo en entorno aislado autorizado; tests de alcance, suplantación, revocación, alias homónimos, duplicación/concurrencia, correcciones y acceso restringido.
- **Contrato de salida para 3AB:** operaciones, entradas/salidas, esquemas de estados locales, clave de correlación de propuesta y enlaces sintéticos, versiones, revalidación y garantías de idempotencia demostradas. No cerrar 3A sin documentarlo.

**NO construir en 3A:** tabla productiva de `ingestion_inbox`, worker/cola, estado semántico de **evento** `APPLIED/REJECTED/AWAITING_CONFIRMATION`, watchdog, incidentes técnicos de procesamiento de eventos, reintentos de eventos, Runtime, Work real, 3AB, 3B, FR-ROUTE/FR-RETRIEVAL, bandeja compartida completa, Relations 2E, dominios sensibles, migración Beta 3, cloud/producción.

**Límite importante:** la espera de una **propuesta Identity** se prueba como estado **local** `OPEN`/`IDENTITY_PENDING`. En 3A no debe existir aún un evento semántico de Work en `AWAITING_CONFIRMATION`; esto se probará en 3AB. De T2C-04/05/10/11/12 se reutilizan **referencias sintéticas y un stub de Work**, sin implementar captura durable de eventos.

## 2. Invariantes de Foundation/Identity

1. **Foundation decide la autorización**, no la inferencia; actor validado en servidor. Nunca aceptar `actor_id`, `owner=true` o `user_metadata` como fuente de permisos en requests.
2. **B+ contextual:** operación interna cubierta por autorización vigente y evidencia suficiente puede efectuarse sin microconfirmación; permiso limitado a edificio 701 no es global para 706. La finalidad, contexto, vigencia y versión cuentan.
3. **Identity no es Work:** crear un referente canónico no prueba la existencia operativa de su unidad. Ni crear identidad ni corregir alias reatribuye trabajos.
4. **Ambigüedad:** `701A` y `701B` no prueban `701C`, homónimos no se eligen por parecido; recurso restringido no se revela ni por errores/contadores.
5. **Propuesta compartida:** dos solicitudes o referencias sintéticas compatibles producen **una** propuesta con **dos** vínculos; duplicados de llamada no producen dos efectos. Reglas y concurrencia probadas con restricciones/transacciones, no solo `SELECT` previo.
6. **Revocación:** revalidar al efecto, incluyendo carrera entre revocación y confirmación; definir precedencia verificable, sin afirmar garantías si no hay prueba.
7. **Estados honestos:** `AUTHORIZED` no es `APPLIED` y `IDENTITY_APPLIED` nunca significa `Work APPLIED`. La estructura física exacta es implementación propuesta, no decisión de propietario por defecto.
8. **Privacidad:** solo contexto mínimo permitido; ningún payload real de Personal/Health/Therapy/Finance/GPS ni audit log con datos sensibles.

## 3. Seguridad y entorno

- Preferir contenedor local aislado de PostgreSQL 17; el propietario debe autorizar el destino real. No reutilizar credenciales ni servicios de Beta 3.
- RLS y `GRANT` configurados y probados de acuerdo con roles/operaciones reales; `TO authenticated` sin condición de alcance **no** implica autorización suficiente. `UPDATE` requiere `USING`, `WITH CHECK` y `SELECT` según corresponda.
- Privilegios `SECURITY DEFINER` solo si indispensables, en esquema no expuesto, sin `EXECUTE` público por defecto; evitar funciones/vistas que eludan RLS. Revisar suplantación, respuestas neutras, filtración de existencia y carrera de revocación.
- Si las pruebas usan roles PostgreSQL simulados, **declarar limitación**: Supabase Auth/JWT/Data API y su integración quedan no verificados; no simular que PostgreSQL puro es Supabase.
- No exponer service_role ni secretos en clientes, Git, pruebas o trazas; versiones fijadas donde aplique.
- Si un test central de seguridad falla, detener aplicación del cambio riesgoso, registrar y corregir con evidencia, sin ampliar poderes.

## 4. Matriz de aceptación 3A

**T2C-01–15 aplicables a Foundation/Identity, sin implementar eventos de dominio.** Mantener sus IDs originales y preservar explícitamente el alcance de cada prueba:

| IDs | Alcance 3A | Criterio |
| --- | --- | --- |
| T2C-01–03 | Resolución, homónimos, falta de sitio | Una identidad correcta o incertidumbre visible, sin atribución indebida |
| T2C-04–05 | Sitio/edificio conocido + unidad desconocida / `701C` | Propuesta `OPEN`/`IDENTITY_PENDING`, **sin evento Work ni resultado semántico `AWAITING_CONFIRMATION`** |
| T2C-06–09 | B+ contextual, revocación y suplantación | Autorización estrecha, no autoaprobación, efecto correcto o denegación |
| T2C-10–11 | Concurrencia/idempotencia con **referencias sintéticas a eventos** | Una propuesta y un único efecto, vínculos individuales conservados |
| T2C-12 | Work cambia antes del efecto | Revalidación con adaptador sintético read-only; ningún trabajo aplicado |
| T2C-13–14 | Opacidad y aislamiento | No exponer referentes/referencias restringidos ni datos sensibles |
| T2C-15 | Alias vs cambio de referente | Corrección versionada, ninguna reasignación `706F→706D` implícita |

**No evaluar en 3A:** T2C-16/17 → **3AB**, fallos de persistencia de recepción/ciclo; T2C-18/19 → **3B**, continuidad real entre agentes y enrutamiento multidominio. Los criterios originales de T2C-04/05 hablan de estado/evento pendiente: reportar **cobertura local parcial de 3A** y completar evidencia del resultado semántico en 3AB, sin modificar la norma rectoría.

**Resultados por escenario:** `PASS` (ejecutado, comando + aserciones + salida real + versión/entorno + commit), `FAIL`, `BLOCKED`, `NOT RUN`, o `PARTIAL` solo para cobertura de contrato claramente delimitada (p. ej. 04/05). **Nunca declarar `PASS` total del T2C original cuando un subrequisito depende de 3AB**.

**Seguridad crítica requerida para proponer cierre 3A:** verificación de alcance de permisos, revocación, suplantación, idempotencia concurrente y ausencia de exposición a roles no autorizados, más contrato consumible por 3AB. Si alguna es `FAIL`/`BLOCKED`, entregar PR parcial, sin declarar terminado.

## 5. Hitos y entrega a Codex

1. Preflight: autorización, git remoto, contenedor local aislado, versiones/documentación.
2. **M1 Foundation:** actores y capacidad contextual, evaluación/revocación, tests de aislamiento.
3. **M2 Identity:** referentes/alias, propuestas compartidas, resolución, corrección y tests.
4. **M3 Efectos locales:** confirmación validada, `AUTHORIZED` vs `APPLIED`, versiones/concurrencia, adapter Work read-only.
5. **M4 Tests/handoff:** suite, seguridad, contrato versionado de consumo para 3AB, `SOURCES.md`, `ROADMAP.md`, `HANDOFF.md`, SQL/migraciones versionadas; commits/push a rama y PR no fusionada.

**Checkpoints:** después de cada hito significativo y ante límite de contexto verificable, revisar diff/secretos, registrar pruebas/pendientes, commit y push solo a la rama. Nunca inventar un porcentaje de cuota ni afirmar PASS por lectura de código.

**Stop:** falta autorización de 3A/entorno, contexto de actor no confiable, falta de aislamiento, fallas de seguridad, operación dirigida a Beta 3, conflicto CORE/FR/2C o intento de ejecutar 3AB. Detener cambio riesgoso, preservar pruebas seguras y pedir resolución.

**Entrega:** esquema mínimo, migraciones versionadas, funciones/contratos, fixture read-only Work, tests/evidencia, matriz T2C con alcance parcial claramente indicado, instrucciones reproducibles, PR de implementación **sin merge**.

## 6. Transición a 3AB

3A solo es elegible para integración cuando los invariantes esenciales y el contrato de salida estén comprobados. El propietario revisa y decide el merge; **3AB exige una nueva autorización y empieza desde la implementación 3A integrada a `main`**, no desde esta rama de preparación.

No migrar datos reales, no tocar `tfxgsndeaebctdatueox`, no reabrir el backlog de 2B. No empezar 3B.

**Estado actual:** 3A M1–M4 implementados y probados dentro del laboratorio sintético. Revisión/merge pendientes; no iniciar 3AB/3B.

**Cierre documental controlado (instrucción del propietario, 2026-11-17):** no repetir implementación ni pruebas mientras el código probado permanezca intacto y la evidencia final sea suficiente. `explicit_attestation` sigue reservada a revisión externa; el oráculo comprueba referencias sintéticas, no existencia física. La separación B+/confirmación expresa sigue pendiente de revisión contractual. Publicar esta documentación no constituye aprobación técnica ni modifica los contratos/invariantes anteriores. [Investigación y evidencia](evidence/2026-11-17-tramo3a-results.md), [antecedentes preservados](HISTORY.md).
