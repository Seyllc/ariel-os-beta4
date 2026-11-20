# Beta 4 — Objetivo E2E y diseño Supabase candidato (P1)

> **DECISIÓN POSTERIOR DE ALCANCE — 2026-11-20:** Beta 4 es un sistema **para un propietario**, con dominios funcionales que pueden compartir la misma instancia Supabase, almacenamiento y contexto. **No es requisito actual aislar cada dominio en bases/proyectos/roles/credenciales propios ni diseñar permisos separados por dominio**. El proyecto Beta 4 sigue separado de Beta 3 por seguridad del desarrollo y no por el aislamiento entre dominios. No copiar información Therapy/Health/Personal a facts Work, facturas o mensajes ajenos a su finalidad automáticamente. Conservar la opción de añadir aislamiento si el propietario lo pide en el futuro, sin construirlo ahora. El adaptador Work-only sintético es una limitación del piloto. [Alcance canónico](SINGLE_OWNER_DOMAIN_SCOPE.md). Esta decisión posterior prevalece sobre requisitos de separación de dominios de diseños previos; no autoriza datos reales ni modifica Beta 3.

> **DECISIÓN OPERATIVA — IDENTIDAD INDIVIDUAL DE AGENTES NO ES REQUISITO (2026-11-19):** El propietario indicó expresamente: «No me importa que los agentes no se identifiquen». Para el piloto y el siguiente desarrollo funcional de Beta 4, **no exigir identificación individual ni verificación de proveedor de IA como condición de captura, interpretación, aplicación o consulta**. Priorizar el funcionamiento multiagente, captura sin pérdida, recuperación, pendientes y correcciones. Conservar, si ya existe, metadato técnico o etiqueta declarada sin convertirlo en una tarea prioritaria ni bloquear el flujo por ello. Esto **no** cambia el alcance de acceso a Supabase ni autoriza divulgar datos: acceso a la base sigue dependiendo de las conexiones concedidas por el propietario. No confundir la identidad de cada agente con las identidades reales de propiedades, unidades, equipos o personas. No reabrir esta decisión ni repetir advertencias sobre identidad individual de agentes salvo que sea indispensable para una operación concreta.

> **DECISIÓN DEL PROPIETARIO — F3 multiagente (2026-11-19):** La captura e interpretación en lenguaje natural de Ariel OS **NO depende de ChatGPT**. Cualquier agente conectado e integrado (ChatGPT, Claude, Codex u otro) debe poder producir un mismo contrato interoperable de **captura → interpretación versionada → resolución de identidad → efectos de dominio → recuperación**, sin que el agente de origen sea el dueño de los datos ni de las reglas. Cada agente usa su conector/adaptador disponible hacia **Supabase Beta 4**; el plugin existente de Supabase es el camino **verificado para ChatGPT**, NO un requisito universal para otros agentes ni una autorización para crear un MCP personalizado. Foundation conserva el evento original, su `event_id`, procedencia e idempotencia. Interpretaciones posteriores de **cualquier agente** deben apuntar al `event_id` y añadir registros separados (sin modificar `raw_text` ni `raw_payload`); el backend aplica reglas comunes de Identity y Work. Las consultas deben poder continuar desde otro agente sin depender del historial privado del primero. Identidad/permisos por agente son un contrato independiente y aún no están implementados de extremo a extremo. **Prueba de aceptación F3:** agente A captura un evento sintético, agente B lo recupera e interpreta, el sistema preserva ambas procedencias y evita efectos duplicados, y agente C puede consultar el resultado mediante el mismo contrato; ningún cliente usa llamadas especiales de ChatGPT como núcleo del sistema. Esta decisión modifica el alcance del siguiente diseño; **no acredita que ya exista integración multicliente ni autoriza datos reales**.

> **ACTUALIZACIÓN OPERATIVA VERIFICADA — 2026-11-19, posterior al diseño:** F0 Foundation **YA ESTÁ INSTALADO** en el Supabase dedicado Beta 4 mediante la migración `20261119225009_beta4_f0_foundation_capture_pilot` (fuente `experiments/f0/foundation.sql`). Conexión **ChatGPT → plugin Supabase existente**, sin MCP personalizado. Prueba sintética alojada **PASS**: captura `RECEIVED`, lectura posterior del UUID `0170cbb1-ff53-4261-8a5c-948dd43fb718`, cola `QUEUED` con auditoría, replay `DUPLICATE` sin duplicación. **NO** instalados autorización de agentes, Identity, Work, Storage, worker ni interacción P1. Fuente de evidencia: [piloto alojado](https://github.com/Seyllc/ariel-os-beta4/blob/feat/f0-agent-authorization-20261119/docs/beta4/evidence/2026-11-19-f0-hosted-supabase-pilot.md). Las menciones históricas a «sin despliegue» describen el estado **anterior** a este piloto. Solo datos sintéticos, Beta 3 intacto; PR pendientes sin fusionar.

**19-nov-2026 · [DECIDED — decisiones P-E2E-01–04; diseño detallado aún PROPOSED].** Fuente: PDF del propietario, *Ariel OS Beta 4 — Diseño base en Supabase (desde cero)* (15 páginas, 19-nov-2026). Este archivo consolida el objetivo P1 y las elecciones arquitectónicas aprobadas expresamente por el propietario. La elección del camino no aprueba automáticamente su implementación técnica, despliegue ni costo. Autoridad: CORE v1.0, DECISIONS B4-D01–D13 y FUNCTIONAL_REQUIREMENTS. Sin cambios SQL, despliegues, acceso a datos reales ni modificaciones en Beta 3.

## 1. Objetivo operativo prioritario

**Obtener una primera Beta 4 utilizable mediante un pipeline E2E comprobable, no mediante la terminación de todos los dominios.** Work es el caso real primero; Foundation, Identity y la interfaz deben ser independientes del vocabulario Work.

Recorrido P1:
1. Un agente autorizado, desde ChatGPT en Android (voz/foto cuando el canal lo soporte), registra información cruda, **durable, inmutable e idempotente**, incluso sin propiedad, equipo o persona conocida. Si falla la persistencia, no se devuelve un recibo falso.
2. Foundation almacena procedencia, autor autenticado por servidor, fuente, contenido/hash, tiempo conocido y evidencia; Identity registra menciones resueltas, candidatas o no resueltas sin inventar existencia.
3. Runtime procesa después, separa propuestas por dominio y comprueba permisos antes de los efectos. El estado técnico es diferente del resultado semántico APPLIED / REJECTED / AWAITING_CONFIRMATION; fallos técnicos quedan pendientes con incidente y recuperación, no como rechazos ficticios.
4. Work mínimo conserva afirmaciones, soporte, contradicción y relaciones operativas con procedencia. Los trabajos/actividades son eventos; no precisan identidad canónica de trabajo para la captura.
5. Otro agente sin historial privado recupera el contexto autorizado. Si dos referentes encajan, se presenta ambigüedad con razones visibles y se pregunta en vez de escoger.
6. Una corrección registra nueva evidencia, conserva historia y revalida dependencias Work; consultas as_of permiten reconstrucción.
7. Un agente sin permiso obtiene respuesta neutra sin payload, existencia restringida ni datos laterales, con auditoría técnica protegida.

**P1:** cinco actos: captura real, recuperación cruzada, ambigüedad, corrección y acceso denegado. Fixtures solo sintéticos: 821C Bracewood (dos calentadores candidatos), 706A Bracewood (humedad/drywall/pintura), 313 Magnolia (estufa diagnosticada y reemplazada). Diez preguntas de respuesta conocida antes de ejecutar, dos deliberadamente ambiguas; cero pérdidas/duplicados; historial actual/anterior correcto; generalidad con **un** evento sintético de Personal sin modificar Foundation/Identity. **NOT RUN.** No cargar datos reales de tenants.

## 2. Diseño lógico propuesto del PDF

**Destino decidido y provisionado [DECIDED / VERIFIED — P-E2E-01, 2026-11-19]:** proyecto Supabase **nuevo y dedicado** `Ariel OS Beta 4` (ref `lgobfwjdtdnbwcarnlil`), organización **Seyll**, región **Ohio / us-east-2**, PostgreSQL **17.12**. Se creó tras consentimiento expreso del propietario y cotización **$0 USD/mes**, separado de `SSPM OS` / Beta 3. **La autorización posterior de creación no equivale a permiso para desplegar SQL, usar datos reales, ampliar costos o alterar Beta 3.** Arquitectura base PostgreSQL sin grafo dedicado, con tres autoridades y gateway controlado:

- **Foundation:** evento original, evidencia, transición técnica y resultado semántico, incidentes, bandeja de preguntas, agentes, credenciales, grants, auditoría y corridas de interpretación.
- **Identity:** entidades estables, alias con alcance y vigencia, menciones por evento, candidatos, propuestas y correcciones. B4-D13 sigue vigente: vía B+ requiere concesión específica más atestación independiente, o vía propietaria requiere declaración explícita sobre unidad exacta y conserva owner_reported (no inspección física).
- **Work:** claims, claim_support (supports/contradicts), relations derivadas del evento y corrections. Predicados controlados; referencias operativas se vinculan a identidades sin duplicar FKs jerárquicas ni crear grafos paralelos.
- **api:** fachada técnica, no nueva autoridad canónica. **ChatGPT usa la conexión existente del plugin Supabase**, no un servidor MCP personalizado; el plano de autorización de agentes y Runtime se diseña aparte y debe invocar únicamente operaciones autorizadas. Los archivos viven en Storage privado con referencia durable y hash en Foundation; una URL firmada no es almacenamiento perpetuo.

### Invariantes a preservar

- **Capturar primero y resolver después**: nunca bloquear una recepción válida por identidad incompleta. No introducir restricciones de foreign key que obliguen a resolver propiedad para persistir evento.
- **Procedencia/tipo epistémico**: reportado, observado, patrón, hipótesis y decisión explícita permanecen distintos; inferencia no concede permiso ni se convierte en hecho.
- **Corrección temporal**: occurred_at (ocurrencia afirmada) y recorded_at (registro observado), as_of y nueva versión vinculada sin borrar evidencia original. Identity no modifica Work automáticamente.
- **Bandeja híbrida**: confirmación inmediata si bloquea la interacción; otras pendientes compartidas, deduplicadas y reanudables; silencio no autoriza.
- **Concurrencia**: idempotencia y revisión de precondiciones en cada efecto. FOR UPDATE SKIP LOCKED/leases son opciones físicas a probar, no propiedades automáticas de SQL.

**Persistencia [DECIDED — P-E2E-03a, opción B]:** hechos canónicos, eventos crudos, evidencias, afirmaciones, decisiones y correcciones mantienen historia inmutable. **Las colas, leases y proyecciones técnicas reconstruibles sí pueden hacer UPDATE**, siempre que las transiciones relevantes queden registradas en una secuencia de auditoría inmutable, con contexto, autor y tiempo. Esta es una excepción física explícita a la regla estricta del PDF; **no autoriza cambiar hechos**. El SQL existente de PR #11 no demuestra cumplirla y será reemplazado.

**Riesgo de identidad:** la clave única de una entidad confirmada debe distinguirse de los alias no únicos entre homónimos. La sugerencia del PDF de sustituir el lock global por llave natural + ON CONFLICT necesita definir con exactitud esa clave, scopes, reintentos, merges y correcciones. Sin decisión ni pruebas, no se cambia el lock de 3A.

**Riesgo de recepción:** la clave sugerida (source_kind, source_ref, content_hash) requiere regla para reenvíos de una fuente con contenido editado. Misma fuente no debe crear silenciosamente dos eventos canónicos incompatibles.

## 3. Interfaz pública candidata — siete operaciones

| Función | Responsabilidad |
| --- | --- |
| capture_event | Recibo durable con fuente/evidencia, idempotencia; no requiere identidad reconocida |
| resolve_context | resolved / ambiguous / none, solo candidatos permitidos |
| get_context | Resumen progresivo, depth y as_of; leer por event_id aun cuando no exista entity_id resuelta |
| propose_claim | Afirmación epistémica y soporte, validada por autoridad de dominio |
| apply_correction | Retractar, reemplazar, reatribuir, fusionar o revalidar con autor y trazabilidad |
| list_open_questions | Bandeja compartida filtrada por capacidades y alcance |
| answer_question | Decisión auténtica del propietario, aplicada una sola vez y revalidada |

Envoltura propuesta {status, data, trace_id}, con status de transporte ok/ambiguous/needs_confirmation/denied/error. **No confundir** esto con el recibo RECEIVED ni con estados semánticos del evento. Las APIs internas de worker, inspección de incidentes y replay no quedan prohibidas por el número de siete funciones orientadas a agentes.

## 4. Seguridad de Supabase: no copiar sin revisión

- **Autenticación [DECIDED — P-E2E-03b, opción C]: modelo híbrido.** Supabase Auth establece la identidad del propietario; gateway autentica **cada agente** mediante credenciales individuales; Foundation comprueba capacidades **vigentes** por agente/dominio/operación/finalidad/ámbito antes de cada efecto. La concesión/revocación sigue siendo una decisión del propietario y no proviene de etiquetas o argumentos cliente. Formato técnico de credenciales y transporte siguen pendientes de diseño y validación.
- El PDF propone llamadas SQL SECURITY DEFINER bajo service_role. **Peligro conocido:** las claves secret/service_role de Supabase **bypassean RLS**; FORCE RLS en tablas no neutraliza esa capacidad privilegiada. La autorización dentro de los RPC, la seguridad del gateway, privilegios SQL, search_path y auditoría sin fugas requieren revisión particular. No exponer claves secret/service_role a Android/ChatGPT/cliente ni a Git.
- Mantener esquemas privados fuera de Data API automática; permiso EXECUTE mínimo y explícito; considerar deshabilitar Data API si el gateway es la única entrada. Evaluar las opciones actuales de Supabase para claves de servidor, Auth y Edge Functions **antes** de fijar el modelo de credenciales.
- **Canal ChatGPT decidido (19-nov): plugin Supabase existente, no MCP personalizado.** La conexión ya permite consultar el proyecto Beta 4; eso **no** acredita un endpoint de captura seguro ni atribución de agente. No construir ni exigir un servidor MCP propio. Los controles de acceso y trazabilidad para el uso administrativo del plugin siguen pendientes de pruebas.

Referencias oficiales para la decisión posterior:
- https://supabase.com/docs/guides/database/secure-data
- https://supabase.com/docs/guides/functions/auth
- https://supabase.com/docs/guides/api/securing-your-api
- https://supabase.com/docs/guides/platform/backups

## 5. Estado comprobado y relación con las implementaciones

- **3A:** PR #10 fusionada en main (SHA c9d162a3e1eb63e0a8d4f8ee7910722850d9ed50). Las 28 pruebas históricas (23 PASS/5 PARTIAL) solo acreditan ef1afb8; la implementación posterior B4-D13 sigue **NOT RUN**.
- **3AB:** PR #11 abierta **DRAFT**, rama impl/tramo-3ab-event-lifecycle-20261117, migraciones SQL 004–006 en laboratorio sintético **NOT RUN**. **P-E2E-04 [DECIDED, opción B]: reescribir desde cero el código físico 3A/3AB para Supabase**; conservar decisiones CORE/B4-D01–D13 y escenarios como requisitos y antecedentes, **no portar SQL/roles/locks** del laboratorio ni fusionar PR #11 automáticamente.
- **Supabase:** inspección de 19-nov-2026: un proyecto accesible SSPM OS, ninguna rama Supabase y sin despliegue independiente reconocido de Beta 4; dentro hay documentos de arquitectura Beta 4 y runtime Beta 2/Beta 3 existente. **No se tocó**.
- Los principios de CORE y las decisiones B4-D01–D13 siguen vigentes. El PDF es propuesta física y nueva priorización; no reescribe esos registros.

## 6. Roadmap hacia P1, por puertas verificables

| Fase | Propuesta de trabajo | Gate |
| --- | --- | --- |
| F0 — Cimientos | Destino **dedicado aprobado**; provisión/plan/región/costo aún requieren permiso; diseño SQL **nuevo desde cero**, ambiente aislado, migraciones versionadas y PG17/CI con fixtures | SQL reproducible, sin Beta 3 ni datos reales |
| F1 — Captura segura | Conexión existente plugin Supabase → RPC autorizada, agentes/grants, evento crudo, Storage privado, recibos, watchdog; sin MCP personalizado | **Prueba desde ChatGPT con plugin** + reintento sin duplicar + captura sin propiedad; validar el uso en Android |
| F2 — Identity | Menciones, candidatos, dos rutas B4-D13, bandeja reanudable | Ambiguo nunca crea ni aplica; confirmación auténtica revalida |
| F3 — Work mínimo | Claims, soporte, relaciones y correcciones, as_of | Historial corregible; cero efectos de identidad mal atribuida |
| F4 — Interfaz/P1 | Operaciones autorizadas accesibles a través del plugin Supabase, segundo agente, fixtures y preguntas; sin MCP personalizado | Cinco actos P1 y prueba de generalidad, salida archivada |
| F5 — Piloto y corte opcionales | **P-E2E-02 [DECIDED, B]:** tras pasar P1, piloto real Work **limitado**, solo tras autorización operativa explícita. Respaldo/archivo y eventual retiro Beta 3 son fases independientes | No importar datos reales ni cortar/limpiar Beta 3 automáticamente; autorización, respaldo y restauración demostrada |

**Canal corregido por el propietario (19-nov-2026):** el transporte de ChatGPT será la **conexión existente del plugin de Supabase**, no un MCP personalizado. El acceso read-only al proyecto desde ChatGPT está comprobado. Antes de declarar F1, verificar escritura sintética autorizada, atribución/aislamiento de agentes y experiencia efectiva desde Android; no confundir el acceso administrativo del plugin con un gateway mínimo-privilegio. Esta elección de canal no autoriza un deploy cloud.

### Archivo Beta 3 y decisión de plataforma

**Destino resuelto y creado:** el propietario eligió y autorizó provisionar el proyecto Supabase propio `lgobfwjdtdnbwcarnlil` para Beta 4 en `Seyll/us-east-2`, con costo cotizado $0/mes. SSPM OS/Beta 3 permanece separado e intacto. El archivo, respaldo, eventual limpieza o retiro de Beta 3 son decisiones posteriores. No se autorizó ejecutar migraciones cloud, cargar datos reales ni limpiar Beta 3.

Antes de limpiar: inventario de DB, Storage, Edge Functions, Auth/configuración/dependencias, export/backup íntegro, comprobación de restauración, plan de rollback y aprobación final. Una copia de la base **no** incluye objetos binarios de Supabase Storage.

## 7. Decisiones arquitectónicas aprobadas y parámetros todavía pendientes

| ID | Tema | Estado |
| --- | --- | --- |
| P-E2E-01 | Proyecto Supabase **nuevo y dedicado**, separado de SSPM OS/Beta 3 | **CREADO / ACTIVE_HEALTHY** `lgobfwjdtdnbwcarnlil` en Seyll, Ohio `us-east-2`, PG17.12, costo cotizado $0/mes |
| P-E2E-02 | Datos: **opción B**, sintéticos hasta aprobar P1; después piloto real Work limitado y autorizado | **DECIDED** el enfoque; alcance exacto y permiso para datos reales siguen pendientes |
| P-E2E-03 | Persistencia **B**: canon inmutable + técnico mutable/auditable; autenticación **C**: Auth propietario + gateway de agentes + Foundation | **DECIDED** los principios; contratos/credenciales/RLS/worker y pruebas técnicas pendientes |
| P-E2E-04 | **Opción B: reescribir íntegramente la implementación SQL/infraestructura de 3A y 3AB** para Supabase | **DECIDED**; preservar CORE/B4-D01–D13 y antecedentes, no reutilizar directamente código SQL 001–006 |
| P-E2E-05 | Corregir deriva documental posterior a la fusión de 3A | **DOCUMENTARY FIX** |

**Importante:** P-E2E-01–04 permanecen aprobadas (destino dedicado; datos B; persistencia B; autenticación C; reescritura B). La autorización específica **posterior** de crear Supabase ya fue ejecutada: proyecto `lgobfwjdtdnbwcarnlil`. Esto **no** autoriza ejecutar SQL cloud, migrar datos reales, fusionar PR ni alterar Beta 3. La PR #13 contiene un prototipo F0 de Foundation con **PASS sintético** en PostgreSQL 17, no una migración. Diseño completo, seguridad del gateway y P1 siguen **NOT RUN**.

### Aclaración de transporte del propietario — 19-nov-2026 [DECIDED]

ChatGPT se conecta a Beta 4 mediante el plugin Supabase ya instalado y autenticado, **sin servidor MCP personalizado**. No convertir la ausencia de soporte para custom MCP en Android en un bloqueador de este canal. Conservar el modelo híbrido de autorización P-E2E-03b, pero reconocer que el plugin ofrece operaciones SQL administrativas y **no transmite necesariamente una identidad de agente confiable a Foundation**. No asumir privilegios mínimos, atribución criptográfica ni un canal seguro de escritura hasta verificarlos; no introducir secretos en prompts ni desplegar SQL sin la autorización operativa correspondiente. Esta aclaración sustituye referencias anteriores a MCP personalizado para el canal ChatGPT, sin alterar decisiones sobre agentes externos futuros.
