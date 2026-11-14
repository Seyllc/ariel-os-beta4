# Tramo 2C — Contrato técnico mínimo Identity × Foundation

**Fecha:** 2026-11-14. **Estado:** [DECIDED] contrato lógico revisado documentalmente y autorizado para integración por el propietario; **NO implementado ni probado funcionalmente**.
**Autorización:** el propietario aprobó la secuencia **2C (diseño) → 3A (ejecución aislada) → 3B (primera integración vertical)**. El propietario autorizó inicialmente el **diseño de 2C** y después dio luz verde a su **revisión e integración documental**. **No** autorizó iniciar 3A/3B, DDL, SQL mutante, migraciones, pruebas operativas ni alteraciones de Beta 3.
**Autoridades:** [CORE](CORE.md) §5.3/5.5/5.6/5.7, [DECISIONS](DECISIONS.md) P-2A-01–03 y conservación antes de aplicación, [FUNCTIONAL_REQUIREMENTS](FUNCTIONAL_REQUIREMENTS.md) FR-ID/FR-AUT/FR-CON/FR-ING, [ARCHITECTURE](ARCHITECTURE.md) FND/ID/RUN/DOM/REL y aclaraciones del propietario.
**Conformidad:** los resultados y nombres de interfaz aquí propuestos son **contratos lógicos**, no APIs existentes. No crear tablas ni otorgar facultades por redactarlos.

## 1. Objetivo estrecho y demostración elegida

Demostrar, con un fixture **sintético**, que un agente autorizado puede referirse a **Bracewood / edificio 706 / unidad 706F**; Identity identifica de manera inequívoca el objetivo conocido o conserva una propuesta pendiente de crear la unidad, Foundation valida la capacidad vigente, un agente diferente puede retomar esa propuesta sin duplicar efectos y Work recibe únicamente una referencia canónica permitida. Una unidad homónima de otro sitio no debe recibir el trabajo por accidente. **Crear la identidad no certifica su alta en Work**; ese dominio confirma su propia estructura antes de aceptar trabajos.

El criterio de producto es **fluidez por defecto en operaciones internas reversibles y previamente autorizadas**. La seguridad se evalúa silenciosamente, sin convertir ambigüedades corregibles en pérdida de información.

### Dentro de 2C

1. Contratos de resolución de identidad, propuestas, confirmación y vinculación de eventos pendientes.
2. Frontera mínima de autorización Foundation y revalidación antes de ejecutar efectos.
3. Reglas lógicas de idempotencia, concurrencia, revisión/corrección y procedencia.
4. Matriz sintética de aceptación para ejecutar más adelante en 3A/3B.
5. Dependencias explícitas a 3A sin elegir prematuramente esquema físico.

### Fuera de 2C

SQL ejecutable, estructura física final, RLS, implementación del proveedor de autenticación, creación/despliegue de Supabase Beta 4, workers, ingestión universal, interfaz de bandeja completa, relaciones/graph 2E, migración, diagnóstico retroactivo del backlog de Beta 3, modificaciones en Beta 3/SSPM-OS. No crear todo Work ni duplicar su jerarquía física.

## 2. Fronteras de verdad (invariantes)

| Autoridad | Posee | No posee |
| --- | --- | --- |
| **Foundation** | Actores autenticados, concesiones/revocaciones y decisión de acceso por actor/operación/dominio/contexto/versión | Referentes de personas, propiedades, trabajos o evidencia de negocio; no concede poderes por inferencia |
| **Identity** | Referente canónico estable, tipo general, alias contextual, evidencia de equivalencia, propuestas/correcciones de identidad | Jerarquía edificio→unidad, `work.job`, hechos operativos, propiedad legal, autorizaciones de actores |
| **Work** | Complejos/edificios/unidades como **estructura operativa**, relaciones padre-hijo, trabajos y su estado | Referentes/alias globales de Identity; permisos Foundation |
| **Runtime/confirmaciones** | Correlación de evento y decisión pendiente, reanudación; puede consultar el resultado Identity | Autoridad para inventar un objetivo, aprobar su propia política o escribir en Work sin contrato |
| **Fuente/ingesta** | Recepción autorizada durable, referencia/procedencia y eventos dependientes | No implica que todo lo recibido esté materializado o que un error técnico sea `REJECTED` |

**Regla ID-2C-I01:** `RESOLVED` identifica **referente**, no implica permiso para ver datos de Work o para mutar Work. **Regla ID-2C-I02:** la membresía `706F` bajo edificio `706` la confirma Work; un alias normalizado o un sufijo nunca crean esa pertenencia automáticamente. **Regla ID-2C-I03:** el catálogo visible está filtrado por permiso; una referencia oculta no se confirma ni se niega con detalles a un agente sin permiso. **Regla ID-2C-I04:** los agentes no otorgan facultades ni escriben directamente en autoridad ajena.

## 3. Representación lógica mínima (no SQL)

Estas son responsabilidades de datos, **no** un mandato de cinco tablas físicas:

- **CanonicalEntity** — `entity_id` inmutable y opaco, `entity_kind` (p. ej., `person/site/building/unit/organization/project`), estado de identidad, referencia/versiones de procedencia mínimas. No incrustar historias o expedientes sensibles.
- **EntityAlias** — texto normalizado, grafía original cuando está permitido, idioma/tipo, `entity_id`, alcance/contexto autorizado, validez y evidencia. **No imponer unicidad global del alias**; dos `706F` en sitios distintos pueden coexistir.
- **IdentityProposal** — identidad o enlace solicitado, alcance conocido, pruebas/referencias, estado lógico `OPEN/AUTHORIZED/APPLIED/REJECTED/SUPERSEDED`, donde `AUTHORIZED` significa decisión válida **sin** afirmar que el efecto ya se aplicó, y los incidentes de ejecución tienen estados operativos separados, **clave de deduplicación de intención** estable, resoluciones candidatas visibles y dependencias a eventos. No incluye un identificador de evento individual en su clave compartida. Las respuestas restringidas no exponen candidatos invisibles.
- **IdentityDecision** — registro de la **consecuencia de identidad** de una decisión auténtica del propietario o de una política B+ preexistente: actor, referencia opaca a la autorización/decisión custodiada por su autoridad, versiones, comprobación, hora y cambio aplicado/denegado. Runtime/confirmaciones custodia el pendiente y la decisión humana; Identity no crea una segunda verdad sobre quién aprobó ni copia mensajes completos.
- **ResolutionReceipt** — `request_id`, `result`, `entity_id` solo si visible y resuelto, criterio/versión, alcance autorizado, evidencia referenciada y vigencia; si queda pendiente, `proposal_id` y referencia al evento conservado. No guardar expedientes de dominio en auditoría.

**Regla ID-2C-I05:** corrección/vinculación conserva historial, identificadores y precedencia; **no** reatribuye silenciosamente trabajos de Work. Redirección y fusión de identidades quedan fuera de la primera implementación, excepto detección y propuesta de revisión.

## 4. Contratos de operación propuestos

### `identity.resolve(request)` — sin efecto en datos de dominio

**Entrada lógica:** identidad de actor **derivada de sesión autenticada**, `purpose`, `resource_scope`, `reference`, `expected_kind`, `context` (sitio/edificio conocido por su ID, no solo nombre), `source_ref`, `request_id`.

**Salida discriminada** (en respuesta autorizada):

| Resultado | Significado / siguiente paso |
| --- | --- |
| `RESOLVED` | Un referente visible inequívoco: `entity_id`, tipo, evidencia y resolución versionada |
| `AMBIGUOUS` | Dos o más candidatos **visibles** sin desempate autorizado: referencias mínimas o `proposal_id`, sin elegir |
| `UNKNOWN_PROPERTY` | No existe coincidencia conocida **en el ámbito verificable y visible**, sin indicios de entidad oculta; puede proponerse identidad. No afirmar inexistencia global. |
| `UNKNOWN_UNIT_OF_KNOWN_BUILDING` | Work confirma sitio y edificio, pero la unidad indicada no está registrada en su estructura; **proponer**, no inventar |
| `NO_REFERENCE` | No hay información suficiente para intentar la resolución; conservar referencia pendiente si ya fue recibida |
| `UNAVAILABLE_OR_RESTRICTED` | Consulta no autorizada, alcance no comprobable o recurso no revelable; respuesta exterior neutral y estable tanto ante existencia oculta como ausencia, sin candidatos ni indicios |

**Regla ID-2C-I06:** una resolución solo usa atributos y contexto **permitidos**; `UNKNOWN` describe ausencia en el ámbito consultado, nunca inexistencia global. La primera clase de error no debe diferenciar recursos ocultos de inexistentes si esa diferencia filtraría información.

### `identity.propose(request)`

Crear o reutilizar una propuesta autorizada, sin crear la entidad. La **clave de propuesta compartida** incluye autoridad/ámbito permitido + tipo de intención (`create/link/correct`) + referente normalizado + IDs canónicos de sitio/edificio **confirmados** + versión relevante de las precondiciones. **No incluye** `event_id`, `request_id` ni huella de fuente específica, porque eso impediría compartir propuesta entre eventos distintos. Una clave separada de vinculación `proposal_id × source_event_id` deduplica cada evento dependiente; el `request_id` propio conserva idempotencia de cada llamada. Propuestas con contextos incompatibles no se fusionan. Si el contexto cambia, reevaluar y versionar o sustituir propuesta en vez de sobrescribirla.

**Salida:** `proposal_id`, `state`, `pending_event_refs` (referencias filtradas por permiso), ruta de confirmación o de evaluación bajo política vigente. Si la fuente ya fue capturada, el evento original no se borra por identidad desconocida.

### `foundation.evaluate(actor, capability, target_context, purpose)`

Consulta interna no interactiva que verifica **sesión/actor del servidor**, versión de política, vigencia, operación, dominio, contexto y alcance. Devuelve `ALLOW/DENY/NOT_EVALUABLE`, referencia opaca de política, versión, motivo mínimo seguro. **Evidencia, confianza y una respuesta positiva anterior jamás conceden facultades nuevas**. Los mensajes del cliente no pueden declarar `owner=true` ni seleccionar actor arbitrariamente.

**Ruta B+:** si `ALLOW` y objetivo/contexto son inequívocos, ejecutar operaciones internas contempladas por el permiso **sin preguntar cada vez**; si no existe permiso, proponer facultad a quien corresponda, no autoaprobar. Una ambigüedad material bloquea **el efecto afectado**, no la captura inicial autorizada.

### `identity.confirm_or_execute_proposal(proposal_id, decision_ref, expected_version)`

Una sola ruta de **aplicación de cambio de identidad**, que consulta la referencia de una confirmación auténtica custodiada por Runtime/confirmaciones o una **política B+ preexistente** válida para el alcance. La simple posesión de `decision_ref` de un cliente no es autorización; debe validarse contra su autoridad. Una propuesta autorizada puede permanecer sin aplicar; **`AUTHORIZED` no es `APPLIED`**. Justo antes del efecto: revalidar actor, concesión/revocación y versión, identidad/estructura Work, precondiciones, evidencia de unidad, duplicados y `expected_version`. Un `ALLOW` anterior no sustituye esta evaluación.

Salida **local de Identity**: `IDENTITY_APPLIED` (cambio de referente aplicado una vez), `IDENTITY_PENDING` (propuesta pendiente), `IDENTITY_DENIED` (decisión de identidad válida sin efecto), o incidente técnico separado. Estos códigos **no sustituyen** los tres resultados semánticos `APPLIED/REJECTED/AWAITING_CONFIRMATION` de un **evento de dominio**; solo su autoridad puede emitir ese recibo. Si no hay política y no se ha respondido, la propuesta sigue pendiente, no rechazada. No inventar un rechazo semántico para «cerrar» un error técnico.

**Frontera transaccional:** crear la identidad, deduplicar el efecto de identidad y vincular sus referencias de auditoría bajo **una transacción** cuando residen en el mismo almacén. **Work sigue decidiendo si la unidad existe en su estructura operativa y si crea/vincula su registro**; `IDENTITY_APPLIED` no equivale a alta operacional en Work. Si Work aún no la reconoce, la coordinación conserva correlación durable y un estado de vinculación pendiente; no permite asignar trabajos ni afirmar operación completada. Si el efecto posterior pertenece a Work u otro dominio, **no** afirmar atomicidad multidominio sin una garantía probada; Work aplica su propio contrato e idempotencia y emite su recibo independiente. Elegir mecanismos, locks y aislamiento en 3A.

### `identity.correct_alias(request)`

Corrige **ortografía o asociación de un alias del mismo referente**, con evidencia y versión esperada; conserva antecedente según retención autorizada, sin reatribuir trabajos. **Cambiar `706F` por `706D` si son referentes distintos NO es una simple corrección de alias**: se registra una discrepancia y se propone resolución/reasignación explícita por las autoridades correspondientes, **fuera del MVP 3A**. Fusiones y redirecciones complejas son propuestas independientes.

## 5. Propuestas y autonomía proporcional

- **Caso 1, existente:** `Bracewood, 706A` coincide con Identity y Work → devolver la referencia; Work podrá aplicar sus propias reglas. No pedir confirmación por resolver.
- **Caso 2, desconocida bajo edificio válido:** `Bracewood, edificio 706, unidad 706F` → `UNKNOWN_UNIT_OF_KNOWN_BUILDING`; capturar referencia/evento autorizado y abrir **una** propuesta reutilizable. Si el propietario ya concedió permiso `identity.create_unit` para ese sitio/edificio, y evidencia/alcance/precondiciones cumplen, ejecutar sin microconfirmación. Si no hay permiso, dejar confirmación compartida, sin crear unidad.
- **Caso 3, ambigua o incompleta:** `706F` sin sitio inequívoco → `AMBIGUOUS` **solo si** hay varios candidatos visibles, o `NO_REFERENCE` si no existe contexto suficiente. Nunca escoger el primer resultado, afirmar inexistencia global ni atribuir a otro complejo.
- **Caso 4, corrección de referente:** si se registró `706F` y la evidencia apunta a `706D` (dos unidades diferentes), registrar discrepancia y proponer reatribución a la autoridad del hecho afectado; Identity no renombra silenciosamente un referente ni mueve trabajos. Mantener el evento original.

**Umbral de evidencia para creación autónoma:** [PROPOSED, pendiente de validación 3A] permitir reglas explícitas por sitio, edificio y tipo de evidencia, sin exigir comprobantes externos en toda operación; **una afirmación vaga o un patrón de sufijos no bastan**. El propietario decide de antemano el rango de autonomía; no se convierte en aprobación por caso. Este umbral debe parametrizarse y probarse, no esconderse en la heurística de un modelo.

## 6. Concurrencia, corrección e idempotencia

- **ID-2C-I07 — intentos duplicados:** cada petición tiene un `request_id`/clave idempotente de llamada, cada **intención compartida** tiene una clave de propuesta distinta y cada vínculo de evento tiene una clave `proposal_id × source_event_id`. Repetir la petición devuelve el mismo recibo/efecto; distintas peticiones compatibles pueden compartir propuesta y conservar correlaciones independientes. Control transaccional evita carreras; no basta una búsqueda previa.
- **ID-2C-I08 — política revocada:** comprobar política vigente **en el punto de efecto**, no solo al proponer. 3A debe probar explícitamente carrera de confirmación vs revocación y elegir una regla serializable/verificable de precedencia antes de declarar PASS.
- **ID-2C-I09 — evento pendiente:** confirmar identidad replanifica eventos referenciados y revalida autoridad y estado actual; nunca ejecuta planes arbitrarios suministrados por cliente.
- **ID-2C-I10 — corrección:** mantener versiones y evidencia contradictoria sin sobrescribir hechos de Work. La resolución responde con su versión actual para permitir invalidación de caché.
- **ID-2C-I11 — retención segura:** conservar referencia y procedencia mínimas de un evento autorizado con estado recuperable; **no** copiar payloads Therapy/Health/Personal dentro de Identity ni hacer retención indefinida por defecto.

## 7. Matriz de aceptación para ejecutar en 3A / 3B

**TODOS los casos = DISEÑADOS, NO EJECUTADOS.** Datos exclusivamente sintéticos. Ninguno alcanza `PASS` por revisión documental.

| ID | Fixture / acción | Resultado observable |
| --- | --- | --- |
| T2C-01 | Actor válido resuelve `Bracewood/706A` existente | `RESOLVED`, un único ID, contexto y procedencia mínimos |
| T2C-02 | Dos sitios con alias `706F` | `AMBIGUOUS` sin elección por similitud |
| T2C-03 | `706F` sin sitio o edificio confirmado | `NO_REFERENCE/AMBIGUOUS`, sin creación ni efecto Work |
| T2C-04 | Sitio+edificio 706 válidos; 706F sin registro | `UNKNOWN_UNIT_OF_KNOWN_BUILDING`, propuesta única y evento conservado |
| T2C-05 | 701A/701B existentes, solicitud 701C sin política | `AWAITING_CONFIRMATION`, sin crear unidad por sufijo |
| T2C-06 | Política B+ de creación limitada a sitio+edificio; evidencia explícita | Una creación sin nueva pregunta, con recibo y autoridad versionada |
| T2C-07 | Política B+ limitada a 701; solicitud en 706 | Denegación de efecto sin ampliar automáticamente el alcance |
| T2C-08 | Revocación entre propuesta y ejecución | Sin efecto posterior a revocación; orden de carrera verificado |
| T2C-09 | Cliente se autoatribuye permiso o actor del propietario | Sin efecto y sin poder elevar facultades |
| T2C-10 | Dos agentes con **event_id distintos** proponen simultáneamente la misma unidad y ámbito | **Una propuesta compartida**, dos eventos vinculados, una decisión y una identidad; claves de petición independientes |
| T2C-11 | Repetición de evento tras creación | Un único efecto; recibo idempotente |
| T2C-12 | Propuesta confirmada, Work cambió su estructura antes del efecto | Revalidación y espera/denegación, nunca atribución a hermano/padre |
| T2C-13 | Actor sin lectura de identidad restringida consulta alias | Respuesta neutral sin revelar candidatos ni existencia |
| T2C-14 | Actor Work intenta leer contextos sensibles por alias | Sin exposición de Therapy/Health/Personal |
| T2C-15 | Corrección ortográfica de un alias del mismo referente; y caso separado `706F→706D` entre dos unidades | Ortografía versionada sin reescritura Work; cambio de referente exige propuesta y autoridad independiente, sin reatribución implícita |
| T2C-16 | Falla técnica antes de persistir captura | No afirmar `RECEIVED`; error visible, sin recibo falso |
| T2C-17 | Falla técnica después de captura y antes de aplicar | Evento pendiente durable, estado técnico recuperable, no `REJECTED` ficticio |
| T2C-18 | Confirmación atendida en otro agente | Misma propuesta, decisión única; reanuda tras revalidación |
| T2C-19 | Evento de dos dominios con un resultado fallido | Recibos de dominio independientes; no «éxito global» artificial |

**Prueba 3B mínima:** un agente crea/proporciona un evento con `706F`, otro puede recuperar la misma propuesta y reanudarla una vez; Identity emite su recibo local y **Work emite otro independiente** tras validar su propia estructura y autorización, antes de aceptar el registro operativo. No confundir esta prueba con ingesta multidominio completa.

## 8. Dependencias 3A (no aprobadas como implementación)

| Tema | Elección pendiente para implementación | Cómo demostrarla |
| --- | --- | --- |
| Estructura SQL | Tablas/índices necesarios en entorno aislado sin duplicar FKs Work | DDL versionado y revisión de modelo |
| Sesión/actores | Proveedor de identidad/autorización y mapeo a roles de agente | Pruebas de suplantación/revocación |
| Control transaccional | Unicidad contextual, idempotencia, precedencia revocación/efecto | Pruebas concurrentes reales |
| Recepciones y pendientes | Contrato duradero de evento y propuesta reutilizable | Fallos inyectados/reinicio/recuperación |
| Consulta de contexto Work | Interfaz read-only Work para sitio/edificio sin delegar su autoridad a Identity | Casos de homónimos y límites de contexto |
| Seguridad de exposición | RLS/funciones/roles concretos, sin visibilidad cruzada de datos sensibles | Pruebas de permisos y resultados neutros |
| Políticas B+ | Ámbitos y evidencia de creación autónoma aprobables por propietario | Casos permitidos, negados y revocados |

No definir aquí qué instancia/proyecto Supabase se utilizará, ni crear uno. **3A requiere autorización posterior específica**, nueva rama y pruebas ejecutadas en entorno aislado.

## 9. Criterios de entrega de 2C y siguientes pasos

Para dar por entregada **la propuesta 2C**, no «pasarla» automáticamente:
1. Identidad, propiedad de estructura, permisos y creación explicados sin doble autoridad.
2. Todos los resultados de resolución y estados de propuesta tienen significado, incertidumbre y ruta de atención.
3. Idempotencia/revocación/concurrencia documentadas con dudas honestas en lugar de falsas garantías.
4. Escenarios T2C-01–19 trazables a CORE/FR y sin resultados inventados.
5. Fuentes, HANDOFF y ROADMAP actualizados en rama; PR disponible para revisión del propietario.
6. **Detenerse tras la integración documental de 2C** autorizada el 2026-11-14. No fusionar sin autorización (ahora concedida para PR #6), no iniciar 3A ni modificar Beta 3.

**Riesgo a vigilar:** evitar tanto el bloqueo burocrático de eventos corregibles como la creación automática de identidades sin contexto. Capturar y clasificar siempre se distinguen de aplicar un cambio canónico.

## 10. Revisión crítica documental — 2026-11-14

**Método:** contraste manual de este contrato con CORE §5.3–5.7, ARCHITECTURE FND/ID, FUNCTIONAL_REQUIREMENTS FR-AUT/FR-ID/FR-CON/FR-ING y decisiones 2A/2B. No se ejecutaron pruebas ni herramientas de Codex; este registro **no debe atribuirse a una revisión automatizada o a Codex**.

| Hallazgo | Severidad | Resolución documental |
| --- | --- | --- |
| R-2C-01: clave de propuesta incluía evento individual, contradecía reutilización entre eventos | Alta | Separadas clave de intención compartida, idempotencia de llamada y deduplicación de vinculación de eventos |
| R-2C-02: creación de unidad en Identity se confundía con alta operativa de Work | Alta | Recibo local distinto del recibo Work, vínculo pendiente y precondición Work antes de asignar trabajo |
| R-2C-03: `APPLIED` de Identity competía con resultado semántico del evento de dominio | Media | Salidas locales `IDENTITY_APPLIED/PENDING/DENIED` no reemplazan `APPLIED/REJECTED/AWAITING_CONFIRMATION` |
| R-2C-04: corregir `706F→706D` como alias podía reatribuir una unidad distinta | Alta | Corrección ortográfica separada de reasignación de referente; prohibido mover trabajos implícitamente |
| R-2C-05: `NO_REFERENCE` / `AMBIGUOUS` sin sitio podía ser equívoco | Media | Ambigüedad requiere múltiples candidatos visibles; referencia insuficiente no implica inexistencia global |
| R-2C-06: `decision_ref` del cliente podía parecer autorización autónoma | Alta | Se exige validación de la confirmación contra su autoridad antes de aplicar cambios |
| R-2C-07: una propuesta `APPROVED` podía confundirse con un efecto aplicado | Alta | `AUTHORIZED` se diferencia de `APPLIED`; incidentes técnicos nunca crean éxito falso |

**Conclusión documental:** los riesgos anteriores quedan aclarados a nivel lógico; el propietario dio luz verde a **integrar 2C como contrato de diseño**, sin considerar superadas las pruebas de concurrencia, permisos o atomicidad. Las decisiones físicas (3A) y la integración Work (3B) siguen separadas. Mantener como [UNKNOWN] el mecanismo exacto de autorización, revocación concurrente, deduplicación transaccional y retención.
