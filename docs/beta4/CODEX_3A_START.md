# CODEX — paquete de arranque para Tramo 3A (preparación, NO ejecución)

**Fecha:** 2026-11-14 · **Estado:** [PREPARED / NO AUTHORIZED TO EXECUTE].
**Repositorio:** `Seyllc/ariel-os-beta4` (privado).
**Propósito:** entregar a Codex un contrato operativo específico para **3A — Foundation + Identity mínimos ejecutables**, sin convertir esta preparación en autorización para crear recursos, ejecutar SQL ni implementar código.

> **GATE DE AUTORIZACIÓN.** Este documento fue preparado a petición del propietario; **el Tramo 3A no ha sido autorizado para ejecución**. Codex solo podrá comenzar a implementar cuando el propietario autorice expresamente **3A, el entorno aislado y el alcance de escritura**. Hasta entonces: lectura, revisión y propuestas, sin ejecución de migraciones, creación de proyectos, despliegues ni cambios de datos. La aprobación de 2C no implica autorización de 3A.

## 0. Instrucción de arranque para Codex (usar después de la autorización)

**Objetivo de la sesión:** construir el primer módulo verificable de Ariel OS Beta 4: Foundation (capacidades verificadas en servidor) + Identity (referentes, alias contextuales y propuestas idempotentes), usando **solo datos sintéticos y un entorno aislado**. Entregar migraciones versionadas, pruebas reproducibles, evidencia de ejecución, commit/push a una rama propia y PR para revisión. No fusionar automáticamente.

**Antes de comenzar:**
1. Leer, en este orden, `docs/beta4/CORE.md` → `AGENTS.md` → `docs/beta4/DECISIONS.md` → `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` → `docs/beta4/ARCHITECTURE.md` → `docs/beta4/IDENTITY_2C.md` → este documento → `docs/beta4/ROADMAP.md`/`HANDOFF.md`.
2. Verificar `git status`, rama, HEAD remoto y archivos sin publicar. No sobrescribir cambios de otro agente ni repetir tramos integrados. Usar **una nueva rama `impl/tramo-3a-foundation-identity-<fecha>` desde `main` verificado**, nunca la rama de preparación.
3. Confirmar **autorización de ejecución de 3A**. Sin ella, detenerse al terminar la inspección y reportar qué falta. No confundir este brief con la autorización.
4. Descubrir versión real de CLI y comandos mediante `--help`; consultar changelog y documentación actual de Supabase/PostgreSQL **antes de elegir flags, RLS, funciones o migraciones**. No inventar pasos de CLI.
5. Verificar disponibilidad de entorno **local y desechable** (Supabase CLI + Docker/PostgreSQL o equivalente). No asumir que existe ni que está listo. **Si no está disponible, detener la ejecución y proponer alternativa aislada; no crear ni seleccionar un proyecto Supabase cloud automáticamente.**
6. No utilizar Supabase Beta 3 `tfxgsndeaebctdatueox` ni `Seyllc/SSPM-OS` para pruebas, escrituras, migraciones, dumps ni extracciones de payloads. Cualquier consulta histórica extraordinaria requerirá autorización separada. No reutilizar credenciales/proyectos previos.

## 1. Alcance exacto de 3A — MVP ejecutable

**Entregar dentro de 3A:**
- Un esquema/contrato mínimo y versionado para distinguir actores **autenticados** (Foundation) de entidades **referidas** (Identity).
- Evaluación en servidor de capacidad por actor autenticado, operación, dominio, contexto, finalidad y versión de política. Las concesiones **se originan en el propietario**, nunca en inferencias de un agente. Revocación efectiva en nuevas operaciones y revalidación en el **punto de efecto**.
- Identidades canónicas estables y alias **contextuales**, sin unicidad global por texto de alias; resolución diferenciada de `RESOLVED`, `AMBIGUOUS`, `UNKNOWN_PROPERTY`, `UNKNOWN_UNIT_OF_KNOWN_BUILDING`, `NO_REFERENCE` y respuesta neutra para recursos ocultos/restringidos.
- Propuestas de identidad reutilizables: **clave de intención compartida** ≠ **idempotencia de llamada** ≠ **clave del vínculo `proposal_id × source_event_id`**. Dos eventos compatibles deben compartir propuesta sin perder correlación.
- Una ruta de aplicación de identidad que distinga `OPEN` / `AUTHORIZED` / `APPLIED` / `REJECTED` / `SUPERSEDED` (o estados equivalentes justificados) y un estado técnico de incidente separado; **autorización no es aplicación**.
- Recibos *locales* de Identity, sin suplantar `APPLIED/REJECTED/AWAITING_CONFIRMATION` del evento de dominio. Registrar procedencia/versiones/acción/resultado/actor/permiso/clave idempotente en auditoría **mínima y segura**.
- Un **adaptador de prueba Work de solo lectura con fixtures sintéticos** para confirmar sitio, edificio y existencia de unidad. Identity **no** custodia la jerarquía edificio/unidad. No instalar Work real ni crear trabajos; un alias `706F` jamás prueba por sí mismo que exista una unidad.
- Fixtures y pruebas de permisos, homónimos, concurrencia, revocación, corrección permitida y ausencia de filtraciones de identidad restringida. No aceptar evidencia simulada como prueba de ejecución.
- Esquemas/funciones/índices/migraciones escritos como **archivos versionados en Git** y ejecutados únicamente en el entorno aislado **aprobado**; instrucciones de instalación y pruebas repetibles sin secretos.

**No entregar dentro de 3A:** Work productivo, creación/atribución de trabajos, Runtime universal, ingesta multidominio completa, Knowledge, Therapy, Health, Personal, Finance, Relations 2E, GPS, servicios externos, migración Beta 3→Beta 4, recuperación del backlog antiguo, envío de comunicaciones o cualquier despliegue productivo.

**Minimalismo:** no implementar cinco tablas porque el documento 2C enumera cinco entidades lógicas. Elegir el conjunto de estructuras físicas más pequeño que cumpla contratos y pruebas, justificarlo en la PR. No introducir microservicios ni motor nativo de grafos.

## 2. Invariantes que Codex NO puede simplificar

1. **Identity resuelve referentes.** Foundation autentica actores y autoriza operaciones. Work mantiene la estructura física operativa y decide su propia alta/vinculación. Un `IDENTITY_APPLIED` no significa `Work` aplicado.
2. **B+ sin burocracia repetitiva:** una capacidad vigente de alcance estrecho puede ejecutar operaciones internas cubiertas sin nueva pregunta; nunca se amplía por confianza/evidencia o por petición del propio agente.
3. **No vincular por parecido:** `701A` y `701B` no prueban que `701C` exista; `706F` sin sitio confirmado no se asigna a una propiedad.
4. **Capturar ≠ aplicar:** si el ingreso autorizado forma parte del fixture/harness, la falla de interpretación no borra su referencia ni autoriza una mutación; la falla de persistencia no devuelve recibo de recepción exitoso. No construir motor de ingesta universal.
5. **Unicidad real en concurrencia:** deduplicación basada en restricciones/transacciones efectivas, no solo `SELECT` previo. Distintas solicitudes con el mismo objetivo pueden compartir propuesta y conservar vínculos de evento separados.
6. **Revocación y efectos:** comprobar autorización al ejecutar, no solo al preparar; ensayar carrera concurrente revocación vs ejecución, con precedencia documentada. Si no puede probarse, declarar `NO VERIFICADO`.
7. **Privacidad y opacidad:** un agente no autorizado no aprende siquiera que existe una identidad restringida mediante diferencias de respuesta, recuentos, auditoría, índices o errores; no copiar payloads sensibles a Foundation/Identity.
8. **Correcciones:** arreglar una grafía del mismo referente no equivale a cambiar `706F` por `706D` (dos referentes). No modificar trabajos ajenos implícitamente; fusiones/redirecciones complejas fuera del MVP.
9. **Recibos honestos:** diferenciar propuesta `AUTHORIZED`, identidad efectivamente `IDENTITY_APPLIED`, trabajo aceptado en Work y resultado semántico de evento. Error técnico ≠ rechazo semántico.
10. **Ninguna aprobación por efecto lateral:** ni git push, ni política histórica, ni rol administrativo, ni contexto de una conversación constituyen autorización para desplegar, migrar o conceder poderes al agente.

## 3. Enfoque de seguridad y entorno de pruebas

- Preferir **Supabase local efímero** o PostgreSQL aislado de acceso restringido, con dataset 100 % sintético. El repositorio y las migraciones de prueba no deben apuntar al ID de Beta 3 ni a recursos existentes de producción.
- Identidad autenticada del agente proviene de sesión/verificación del **lado servidor**, no de `actor_id`, `owner=true` ni `user_metadata` declarados por cliente.
- Políticas con autoridad guardada en servidor; evitar autorización basada exclusivamente en claims JWT posiblemente obsoletos ante revocación. Elegir un mecanismo comprobable de frescura/precedencia.
- Si se exponen tablas a Data API, comprobar **grants además de RLS**, y RLS en cualquier tabla expuesta, con condiciones por actor/ámbito, no solo `TO authenticated`. Revisar `USING` y `WITH CHECK` de operaciones UPDATE.
- Revisar privilegiados: `SECURITY DEFINER` solo donde sea estrictamente necesario, en esquema no expuesto, revocando `EXECUTE` público y usando contexto de actor confiable; preferir `SECURITY INVOKER`. Evitar vistas que eludan RLS.
- Nada de claves `service_role` en clientes, tokens/secretos en commits, logs o informes. Pin de versiones/lockfiles donde corresponda.
- Antes de entregar: revisión de permisos, consultas directas maliciosas, exposición lateral, y **advisors de Supabase cuando haya CLI/soporte**; si no se pueden ejecutar, registrar `NO VERIFICADO` y motivo, no simular éxito.
- Preferir migraciones generadas mediante comandos del CLI comprobados por `--help` y comprobar el historial local; no ejecutar `apply_migration` contra un proyecto cloud ni inventar nombres de archivos.

## 4. Matriz de pruebas y criterios verificables

**Fuente principal:** `docs/beta4/IDENTITY_2C.md` §7 (T2C-01–19). Aquí se distribuye trabajo para evitar construir 3B dentro de 3A.

| Gate | Casos | Alcance y condición |
| --- | --- | --- |
| **3A núcleo, OBLIGATORIOS** | T2C-01–11, T2C-13, T2C-14 | Resolución, propuestas, permisos B+, revocación, suplantación, concurrencia, repetición y opacidad; **ejecutar en entorno aislado**, guardar evidencia |
| **3A precondiciones y corrección, OBLIGATORIOS antes de cierre total 3A** | T2C-12, T2C-15 | Revalidar estructura Work mediante adaptador sintético; corrección ortográfica vs cambio de referente, sin mutación Work |
| **3A robustez de recepción (harness acotado), OBLIGATORIOS antes de cierre total 3A** | T2C-16, T2C-17 | Fallos antes y después de recepción; **mínima captura/recibo sintético**, no universalizar ingesta |
| **3B, FUERA de 3A** | T2C-18, T2C-19 | Continuidad real entre clientes/agentes y evento multidominio con resultados independientes; solo diseños conservados |

**PASS:** comando reproducible ejecutado, entorno/versiones identificados, aserciones y resultados reales, SQL/fixture no sensible, rama/commit de evidencia. **FAIL:** una aserción contradice resultado. **BLOCKED:** dependencia ausente o gate externo. **NOT RUN:** diseñado sin ejecutar. **No marcar `PASS` por lectura de código**.

**Stop conditions de 3A:** si no hay autorización explícita, no hay aislamiento verificable, faltan credenciales sin acceso seguro, una migración apunta a Beta 3, hay modificación accidental de producción, un test revela fuga de datos entre roles, existen conflictos con CORE/FR o falla una propiedad de seguridad central. Detener operación peligrosa, preservar evidencia segura y pedir decisión; no improvisar permisos ni saltar pruebas.

## 5. Orden de trabajo por hitos (recomendación para Codex)

1. **Preflight — no escribir:** autorización + base Git, disponibilidad del CLI/Docker, destino aislado y documentación actual. Reportar bloqueos pronto; no construir nube por defecto.
2. **M1 Foundation:** definición mínima de actor confiable, concesión/revocación versionada, `evaluate`, tests denegación, alcance, suplantación, revocación y no filtración.
3. **M2 Identity:** entidad/alias contextual, resolución, propuesta reutilizable/clave compartida, vinculaciones idempotentes y tests de homónimos.
4. **M3 Efectos protegidos:** estado `AUTHORIZED` frente a `APPLIED`, permisos en punto de efecto, recibos locales, concurrencia; adaptador Work sintético.
5. **M4 Robustez:** corrección de alias sin reasignación de referente, fixture de fallo de captura/recuperación, revisión RLS/roles/advisors.
6. **M5 Entrega:** correr suite y revisión de seguridad, guardar evidencia sin secretos, actualizar `HANDOFF.md` tres secciones, `ROADMAP.md` y `SOURCES.md`; commit/push rama de 3A y abrir PR. No integrar a `main` sin aprobación posterior.

**Checkpoint cada hito:** commit/push si se revisó el diff y no revela secretos. Documentar qué pasó/qué falló. Si la cuota/tiempo de Codex no permite terminar todo, entregar el trabajo **parcial** etiquetado honestamente en vez de declarar cierre.

## 6. Entregables mínimos de PR de Codex

1. Migraciones y esquema versionados, explicación de decisiones físicas y frontera FND/ID/Work.
2. Funciones/interfaces mínimas con permisos, estado, idempotencia y recibos; sin APIs abiertas por accidente.
3. Fixtures sintéticos, harness/automatización de tests y comandos reproducibles.
4. Matriz T2C-01–19 con resultados por caso `PASS/FAIL/BLOCKED/NOT RUN`, evidencia y motivo de cualquier diferimiento.
5. Verificaciones de seguridad (RLS/grants/roles, suplantación, revocación, `SECURITY DEFINER`, leakage) y límites demostrados.
6. Plan de reinstalación local/reproducción y limpieza del entorno aislado.
7. `HANDOFF.md`, `ROADMAP.md` y `SOURCES.md` actualizados en **la rama de 3A**, indicando commit, entorno y pruebas; PR sin fusionar.
8. Riesgos/resoluciones abiertos en las decisiones como **propuestas**, no decisiones del propietario inventadas.

## 7. Reglas de aceptación y siguiente transición

- El propietario **no autoriza 3B** por aprobar 3A. 3B debe plantearse con su propio gate y adaptadores de agentes, después de verificar el 3A ejecutable.
- **No se requiere migrar retrospectivamente el backlog de 269 eventos anteriores al parche de Beta 3**. Su diagnóstico 2B permanece como fuente, no como mandato de reconstrucción histórica.
- Si M1–M3 pasan pero robustez o seguridad no, no afirmar `3A COMPLETE`; publicar PR parcial con bloqueos y plan de reparación.
- Nada de despliegue de producción, migración, conexión a credenciales reales, escritura al historial, ni merge automático.

## 8. Estado de esta preparación

- [VERIFIED] 1/2A/2B/2C ya integrados como documentación/diagnóstico en `main` antes de preparar este paquete.
- [DECIDED] El propietario quiere **reservar a Codex toda la creación/implementación**; esta conversación solo prepara la ejecución.
- [PREPARED] Este documento es una **especificación operativa** para Codex, no prueba ni código.
- [NOT AUTHORIZED] 3A, 3B, entorno cloud, mutaciones SQL, datos reales, migraciones, deploys, merges de implementación.
- [NEXT] Revisar/integrar este brief documental a `main` cuando el propietario lo autorice; posteriormente **autorizar 3A explícitamente y el entorno** antes de pedirle a Codex que comience.
