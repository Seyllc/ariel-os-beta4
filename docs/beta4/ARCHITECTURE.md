# ARCHITECTURE — Autoridades, identidad y límites del Runtime

> **[DECIDED — 2026-11-20, PRECEDENCIA DE ALCANCE]:** Producto personal de **un solo propietario**, con **dominios lógicos y contexto compartido**. Ningún dominio exige por defecto base/proyecto/credenciales o una frontera de acceso físicamente aislada. Work, Office, Finance, Personal, Health y Therapy mantienen autoridad semántica y procedencia; compartir almacenamiento no autoriza insertar material Therapy/Health/Personal en invoices, registros Work o comunicaciones por mera coincidencia de conversación. La política Work-only actual es **solo un fixture sintético**; el futuro flujo conversacional podrá abarcar múltiples dominios en el mismo entorno. Se reserva la opción de añadir aislamiento cuando se requiera, pero **no es gate actual**. [Decisión vigente](SINGLE_OWNER_DOMAIN_SCOPE.md). Esta decisión posterior aclara las matrices 2A históricas y elimina su lectura como obligación de silos; permisos del propietario y privacidad ante terceros continúan relevantes.


> **Actualización posterior al diseño 2A (2026-11-19):** [Beta 4 — E2E Supabase target / P1](E2E_SUPABASE_TARGET.md) consolida la prioridad E2E y las elecciones aprobadas **P-E2E-01–04**: proyecto Supabase nuevo/dedicado; datos **B** (sintéticos hasta P1 y piloto limitado sujeto a aprobación); persistencia **B** (canon inmutable y estado técnico mutable/auditable); autenticación **C** (Supabase Auth propietario, gateway individual por agente, Foundation valida); reescritura **B** de toda la implementación física 3A/3AB, preservando CORE/B4-D01–D13 como requisitos, **sin portar SQL**. La matriz 2A histórica sigue vigente en su nivel conceptual. El gateway, los RPC, el modelo de estados, RLS y los mecanismos de seguridad requieren diseño y pruebas; el código del laboratorio anterior no es un deployment Supabase.


**Versión de trabajo:** 2A / cierre documental 2026-11-13. **Estado:** propuesta de arquitectura lógica para revisión; ningún contrato está implementado.
**Base documental:** `c7ec9c2cfa04da4e04f30ab343ac7191bd011147`. Alcance: [GOALS](GOALS.md). Procedencia: [SOURCES](SOURCES.md#fuentes-de-tramo-2a-2026-11-13).

## 1. Autoridad y vocabulario

- [DECIDED] CORE v1.0 rige todo Ariel OS. B4-D01–D12 y FR-AUT/CON/ID/ING/RUN/ROUTE/RETRIEVAL permanecen vigentes. Un propietario, agentes distintos, autonomía B+ concedida/revocada expresamente; relevancia no concede lectura, persistencia ni acción.
- [PROPOSED] Los componentes siguientes son responsabilidades dentro de un monolito modular, no servicios obligatorios. La asignación concreta de custodia es propuesta; las restricciones aprobadas no se relajan.
- [PROPOSED] **Dato canónico:** estado aceptado por su autoridad. **Evidencia:** fuente o referencia que respalda/contradice una afirmación. **Inferencia:** interpretación con autor y alcance, nunca permiso ni observación por defecto. **Permiso:** decisión autorizada vigente sobre agente/operación/dominio/contexto/finalidad; no se deduce de los anteriores.
- [PROPOSED] **Identidad de entidad** significa a qué referente se alude; **identidad de agente/propietario** identifica al actor autenticado. Una persona representada en Identity no obtiene acceso al sistema por existir allí. Foundation verifica actores; Identity resuelve referentes.
- [PROPOSED] **Poseer** un concepto significa decidir su validez y corrección mediante contrato. No significa que cada componente disponga de una tabla o copie todos los datos que consulta.
- [PROPOSED] Los nombres de contratos FND/ID/RUN/DOM/REL son identificadores documentales locales; no endpoints ni estructuras que se afirmen existentes en Beta 3.

## 2. Matriz A — Propiedad, acceso y cambio

[PROPOSED] Todas las asignaciones concretas de las matrices A/B requieren revisión. Se apoyan en CORE 4–7, B4-D03–D11 y los FR citados en cada contrato. Consultar significa hacerlo a través de contratos autorizados, con permiso vigente en cada salto. Proponer nunca obliga a persistir ni concede permiso para hacerlo.

| Componente | Posee canónicamente | Puede consultar | Puede proponer / modificar | Autorización necesaria |
| --- | --- | --- | --- | --- |
| Foundation | Registro de actores autenticados, políticas vigentes/versiones y revocaciones válidamente autorizadas; catálogo de contratos; recibos mínimos de evaluación de acceso | Contexto mínimo de actor, operación, finalidad, recurso y sensibilidad; no requiere cuerpos de dominio para evaluar permisos | Evaluar permisos; registrar concesiones/revocaciones validadas y evidencia técnica mínima. No concede políticas por sí mismo | Propietario concede/amplía/revoca poderes. Cambio de una política nunca se autoriza por evidencia estadística ni por una petición del propio agente |
| Identity | Referentes canónicos estables, alias contextualizados, enlaces de identidad y correcciones de equivalencia; resultado de resolución | Identificadores/alias y contexto de pertenencia permitido, vía el dominio que lo posee | Resolver; proponer crear/vincular/corregir; aplicar identidad solo bajo autorización específica y precondiciones. No cambia hechos de dominio | Regla inicial: aprobación para desconocidos; excepción solo con política previa estrecha. Fusión/redirección con efectos exige autorización expresa, sin trasladar datos automáticamente |
| Runtime | Estado técnico de coordinación, correlación, pendientes y referencias de continuidad; custodia del trámite de confirmación, no autoridad de su contenido | Capacidades y contratos permitidos, resoluciones Identity, recibos y contexto mínimo autorizado por cada dominio | Clasificar, recuperar, coordinar solicitudes y propuestas; actualizar su estado técnico. Solicitar una mutación a su autoridad, nunca escribir estado de dominio directamente | Cada lectura, propuesta persistente y acción exige su permiso. Un plan del cliente no autoriza ejecución; tampoco un recibo técnico |
| Work | Trabajo operativo, tareas, estado de ejecución y estructura física operativa de propiedades/unidades; referencias a identidades | Identidades y contexto operativo autorizado; referencias de otros dominios solo si el contrato vigente lo permite | Proponer/resolver cambios operativos y relaciones estructurales propias; solicitar identidad nueva sin inventarla | Mutaciones Work conforme a política y objetivo inequívoco; crear identidad desconocida sigue ID. Acceso Work no concede autorización financiera |
| Projects | Iniciativas, decisiones de proyecto, hitos y dependencias de proyecto | Recibos y contexto permitido de participantes/dominios | Cambiar su proyecto bajo contrato; referenciar trabajo o decisiones sin apropiarse de ellos | Política Projects. El estado del proyecto no autoriza ejecutar trabajo ajeno ni sustituir Git como autoridad de desarrollo Beta 4 |
| Office | Documentos administrativos, cotizaciones, **facturación e invoices**, versiones, aprobaciones y estado de emisión/entrega; gestión documental y seguimiento de cobros | Datos mínimos autorizados por Work/Finance/Identity para preparar y enviar documentos; referencias verificables a trabajos, horas y materiales | Crear/proponer/corregir/emitir invoices y documentos, gestionar su proceso y seguimiento; no determina por sí mismo movimientos financieros ni acredita un pago | Permiso específico para emitir/enviar; leer un contacto o trabajo no autoriza cobro, comunicación externa ni registrar pagos |
| Finance | Hechos y estado financiero aceptado, movimientos y conciliación financiera | Evidencia financiera y referencias administrativas autorizadas | Validar/proponer/corregir hechos financieros propios; no alterar ejecución Work | Capacidad Finance y autorización de acción aplicable; emitir un documento Office no demuestra pago |
| Personal | Hechos, preferencias y experiencias personales bajo su contrato; no credenciales de actor | Evidencia y contexto personal autorizado; enlaces a otros dominios con permiso independiente | Corregir hechos reportados o preferencias de su ámbito; no aprobar permisos en nombre del propietario | Persistencia conforme a contrato/consentimiento; preferencias narradas no son concesiones de capacidades |
| Health | Observaciones y antecedentes de salud, interpretaciones identificadas como tales | Fuentes y contexto de salud autorizados | Registrar/corregir datos propios con procedencia; ninguna inferencia se vuelve observación silenciosamente | Permisos sensibles específicos y elegibilidad de persistencia; no basta relevancia temática |
| Therapy | Relatos, formulaciones e hipótesis terapéuticas con su estatus epistémico | Historial/evidencia terapéutica permitidos | Proponer/revisar interpretaciones; registrar únicamente lo elegible por contrato | Autorización sensible; emoción incidental no autoriza registro ni patrón |
| Communication / fuentes | Referencias de origen, hilo y contexto comunicacional; custodia del original solo donde esté autorizada | Fuente externa o contenido de entrada dentro del alcance de acceso/retención | Vincular procedencia y registrar recepción; conserva historial de correcciones de la fuente. No decide la verdad de todos sus contenidos | Acceder/archivar/enviar son operaciones diferentes; preservar una referencia no autoriza abrir el contenido |
| Knowledge | Síntesis de conocimiento aceptadas en su ámbito, con soporte y revisiones; no autoridad sobre los hechos originales | Fuentes autorizadas y sus condiciones de reutilización | Proponer/promover/corregir síntesis sin reescribir fuentes | Promoción y exposición bajo contrato; una síntesis no elimina restricciones de sus fuentes |
| Relaciones / proyecciones | Solo estado derivado reconstruible y procedencia de la proyección; ninguna segunda autoridad sobre hechos o identidad | Acontecimientos autorizados del productor y referencias canónicas visibles | Derivar/invalidar/reconstruir relaciones; proponer candidatos, nunca cambiar la fuente por inferencia | Proyectar y consultar requieren ámbito permitido; no elude permisos por pasar por un índice |
| Clientes y agentes | Ningún estado de dominio por poseer una conversación; borradores locales no son canónicos | Respuestas autorizadas para su identidad y tarea | Solicitar/proponer mediante contratos; ejecutar solo capacidades concedidas | No autoaprobación, suplantación del propietario ni transferencia de permisos entre agentes |
| GPS / tiempo / traslados (reservado) | [UNKNOWN] Contrato futuro, todavía sin autoridad operativa habilitada | Ninguna nueva lectura/seguimiento autorizada por 2A | Solo reserva del ámbito; no activación | Consentimiento y contrato futuro explícitos; B4-D09 |

[PROPOSED] Frontera Identity/Work: Identity responde **qué entidad**; Work responde **qué estructura operativa y trabajo**. Un enlace padre/hijo de Work no se duplica como identidad ni como arista inferida. Si cambia una referencia Identity, Work debe revalidar cualquier efecto; la corrección de identidad no reescribe automáticamente trabajos.

[DECIDED 2026-11-20] Frontera Office/Finance (Office sustituye al nombre histórico Admin): estado de documento y estado de movimiento financiero son conceptos distintos, vinculables por referencia. El modelo exacto de cobros/saldos sigue pendiente P-2A-03; no se asigna una misma verdad a ambos.

**Nomenclatura vigente:** [Office](OFFICE_DOMAIN.md) es el nombre canónico del dominio anteriormente llamado Admin/Administración; Work mantiene la ejecución de reparaciones y los datos operativos que pueden fundamentar un invoice. Este cambio de nombre no crea un esquema de base de datos ni acredita módulos implementados.

## 3. Matriz B — Exclusiones, tiempo y ambigüedad

[PROPOSED] Regla común: conservar fuente/referencia, emisor cuando esté permitido, momento de registro, periodo de validez conocido, autor de interpretación y relación de corrección. Distinguir «fecha conocida» de «fecha ocurrida»; no inventar periodos. Una corrección conserva trazabilidad sin exigir retener indefinidamente todo contenido. La exposición de auditoría también requiere autorización. Estos requisitos se aplican a cada fila.

| Componente | Información que no debe recibir/exponer | Procedencia, vigencia y corrección propias | Desconocido / ambiguo / contradictorio |
| --- | --- | --- | --- |
| Foundation | Payloads de salud, terapia, finanzas, GPS o conversaciones en registros técnicos generales; secretos en recibos | Referencia a concesión del propietario, versión/revocación y evaluación; referencia opaca cuando el recurso es sensible | Sin actor o permiso verificable: denegar el efecto; no tratar indisponibilidad de política como autorización |
| Identity | Expedientes sensibles, inferencias psicológicas o saldos para resolver un nombre; catálogo universal visible a cualquier agente | Evidencia de alias/equivalencia, contexto, vigencia y correcciones; existencia/alias filtrados por ámbito | No elegir homónimo, crear por sufijo ni equiparar «no visible» a «no existe». Resolver con contexto autorizado o proponer; no filtrar candidatos restringidos |
| Runtime | Contexto que excede la delegación efectiva; payloads restringidos en memoria compartida, trazas o respuestas Work | Correlación y referencias a recibos/fuentes/versiones; continuidad recuperable con permisos actuales | Mantener incertidumbre; parar efecto afectado, solicitar contexto mínimo o confirmación legítima. Error técnico no inventa resultado de dominio |
| Work | Datos/identidades sensibles de Personal/Health/Therapy/Finance ni existencia inferida desde índices restringidos | Origen de hecho operativo y objetivo; historial de corrección del productor | No atribuir trabajo a padre/hermano; conflicto de identidad bloquea efecto. «No pagado» no se vuelve hecho financiero por recepción en Work |
| Projects | Payload sensible copiado al proyecto por ser relevante; privilegios de otros agentes | Referenciar fuentes y decisión/versión; Git conserva diseño Beta 4 | Registrar incertidumbre de su proyecto sin resolver hechos ajenos ni otorgar permisos |
| Admin | Información sensible no necesaria para documento; historias completas por conveniencia | Documento/versiones y referencias a datos vigentes usados; corrección explícita | Discrepancia documental/financiera se conserva y dirige a su autoridad; no sobrescribir Finance |
| Finance | Historia terapéutica, GPS o contexto personal no autorizado | Fuente de movimiento/conciliación, fecha conocida y correcciones; no confundir factura con pago | No inventar movimiento por inferencia de texto o factura; pedir evidencia/decisión según contrato |
| Personal | Expedientes Health/Therapy completos sin permiso; credenciales/autoridad política por asociación | Hecho reportado, fuente y revisión separados de inferencia | Conservar versiones contradictorias y pedir aclaración necesaria, sin convertir relato en autorización |
| Health | Datos de otros ámbitos por mera asociación; no exponer salud a Work | Observación vs interpretación y periodo conocido; corregir interpretación sin modificar fuente original | Evidencia insuficiente permanece insuficiente; no elevar una hipótesis a hecho |
| Therapy | Relatos de Therapy en salidas a terceros (facturas, mensajes, documentos); hechos de Therapy convertidos en hechos de otro dominio. **[REVISADO 2026-11-27]** cualquier agente puede leer Therapy cuando la conversación lo hace pertinente | Relato, formulación e hipótesis separados, fuentes favorables/contradictorias y revisiones | No fabricar patrones; ambigüedad no justifica persistir o compartir más |
| Communication / fuentes | Archivo general de todos los cuerpos sensibles accesible transversalmente | Original/referencia separados de interpretaciones; cambios de fuente registrados; retención gobernada | Fuente ausente: referencia/pista autorizada o limitación; no reconstruir texto inventado |
| Knowledge | Síntesis que permitan deducir contenido restringido por cambiar su etiqueta | Referencias versionadas a soporte, vigencia y corrección propagable a la síntesis | Contradicción vuelve la síntesis revisable, no reescribe evidencia; retirar exposición si ya no puede justificarse |
| Relaciones / proyecciones | Aristas/candidatos sensibles visibles para Work; copias de FKs como verdad competidora | Referencia al acontecimiento/productor y versión; invalidación por corrección/restricción; reconstrucción | No completar extremos desconocidos ni resolver homónimos por proximidad; proyección obsoleta no prueba estado actual |
| Clientes y agentes | Credenciales ajenas, datos fuera de capacidades, explicaciones que filtren recursos restringidos | Respuestas conservan procedencia/alcance; caché no sustituye revalidación en nuevas operaciones | Declarar límite sin revelar existencia sensible; transferir tarea por referencias autorizadas, no por copiar todo el historial |
| GPS reservado | Localización real o seguimiento continuo por defecto | [UNKNOWN] Retención/precisión/corrección futuras | No activar para resolver ambigüedad de trabajo o facturación |

## 4. Contratos mínimos propuestos

[PROPOSED] Entradas/salidas siguientes son obligaciones lógicas, no formatos API, enums físicos ni mecanismos de implementación. Ningún nombre permite invocar una función histórica de escritura. Una propuesta puede existir como borrador sin efecto; persistirla también exige permiso.

### FND — Gobierno común y autorización

**Fuentes:** CORE 4.6/7; B4-D03/D04; FR-AUT-01–05 y FR-RUN-03.
**Responsabilidad propuesta:** verificar actor y autorización en servidor; custodiar políticas autorizadas y recibos mínimos; descubrir capacidades sin revelar recursos restringidos.

- **Entrada:** actor verificado, operación/autoridad destino, propósito, ámbito del objetivo, referencias a autorización y contexto mínimo. Datos de identidad enviados por el cliente no son autenticación.
- **Salida:** evaluación autorizada/denegada/no evaluable con referencia/versiones y motivo visible solo al rol permitido. No devuelve datos de negocio.
- **FND-I1:** evidencia/confianza/clasificación/identidad resuelta nunca concede capacidades.
- **FND-I2:** sin política vigente aplicable no hay efecto; permisos se revalidan en nuevas ejecuciones, incluso después de confirmación y cambio de agente.
- **FND-I3:** custodiar una política no permite aprobarla; registro de una concesión exige procedencia verificable del propietario. Una política conflictiva bloquea el efecto afectado.
- **FND-I4:** auditoría registra lo mínimo; no sirve como canal lateral ni como copia del estado de dominio.
- **Aceptación diseñada:** S01, S02, S12, S15. Debe observarse cero efecto sin autorización, denegación tras revocación y trazas sin contenido restringido.
- **Pendiente:** P-2A-01/04; mecanismo de autenticación, revocación y consistencia. No se fija un modelo de credenciales.

### ID — Resolución canónica y propuestas de identidad

**Fuentes:** CORE 5.3; B4-D06; FR-ID-01–05; FR-AUT.
**Responsabilidad propuesta:** resolución dentro del ámbito visible y cambios canónicos autorizados; delegar al dominio los hechos y la estructura que posee.

- **Entrada:** referencia incompleta, tipo/contexto permitido, actor/propósito y evidencia referenciada. El dominio aporta contexto estructural bajo permiso.
- **Salida:** identidad resuelta con procedencia/alcance/vigencia, ambigüedad entre candidatos visibles, desconocido dentro del ámbito consultado o ausencia de referencia. Una restricción de acceso produce una respuesta que no revela candidatos ocultos.
- **ID-I1:** antes de una mutación de dominio debe existir objetivo canónico inequívoco y autorizado; si cambia la resolución, se revalida antes del efecto.
- **ID-I2:** crear identidad desconocida requiere propuesta y aprobación o política previa específica. La creación es el paso controlado que establece la identidad, no una excepción para mutar un objetivo inventado.
- **ID-I3:** alta de identidad y dato específico de dominio requieren cada una su autoridad; no permitir un hecho de dominio aplicado sin vínculo válido. Garantía atómica/idempotente exigida por FR-ID-04, mecanismo pendiente.
- **ID-I4:** alias parecidos, sufijos o confianza alta no demuestran existencia/parentesco. Fusión o corrección no reatribuye automáticamente historia de otros dominios.
- **Aceptación diseñada:** S03, S04, S05, S13. Cero efecto sobre candidato incorrecto; propuesta conserva incertidumbre; dos solicitudes equivalentes no deben producir dos identidades.
- **Pendiente:** P-2A-02/04; algoritmos, equivalencias, coordinación de alta y corrección, dentro de unidades posteriores autorizadas.

### RUN — Coordinación, continuidad y frontera de estados

**Fuentes:** CORE 5.1/5.2/5.5/5.6; B4-D05/D07/D08/D11; FR-RUN/ROUTE/RETRIEVAL/CON.
**Responsabilidad propuesta:** coordinar contratos y conservar estado técnico/pendientes compartidos bajo permisos; no decidir hechos canónicos de los dominios.

- **Entrada:** solicitud y fragmentos dentro de una delegación autorizada, referencias de origen, resoluciones y recibos de autoridades. La capacidad del Runtime no es la unión automática de todos los permisos del sistema.
- **Salida:** respuesta/contexto permitido con procedencia e incertidumbre, acciones propuestas, referencias a resultados de cada autoridad y siguiente paso visible para ese agente.
- **RUN-I1:** separar clasificar → recuperar autorizado → interpretar por contrato → decidir elegibilidad → comprobar permiso de efecto → ejecutar/confirmar. Cada consulta requiere permiso antes de recuperar, no solo al escribir.
- **RUN-I2:** ingesta multidominio debe pasar por un contexto de entrada autorizado para tratarla. Un agente Work no recibe ni aprovecha un fragmento Therapy por necesitar clasificarlo; si el contexto de entrada no tiene permisos, no se abre/propaga contenido restringido. No basta ocultarlo en la respuesta final. **[SUSTITUIDO 2026-11-27 — sin barreras entre dominios/agentes; regla de pertinencia y límite de salida: [THERAPY_V1](THERAPY_V1.md), DECISIONS T0-01]**
- **RUN-I3:** Runtime posee intentos, correlación y coordinación; la autoridad de dominio emite resultado semántico; la persona autorizada responde a decisiones humanas. Custodiar la confirmación no equivale a concederla.
- **RUN-I4:** aceptación técnica no significa `APPLIED`. Mantener `APPLIED/REJECTED/AWAITING_CONFIRMATION` según B4-D07; error técnico no inventa rechazo ni una pregunta humana. No se diseña aquí una máquina de estados completa.
- **RUN-I5:** nuevo agente recupera referencias/pendientes con permisos actuales; ninguna caché, historial privado o respuesta antigua permite reutilizar autorización revocada. Solicitud compartida no implica visible para todos.
- **RUN-I6:** los resultados se conservan por autoridad/unidad semántica. No declarar éxito global ni atomicidad multidominio por éxito parcial; política de agregación/compensación pendiente.
- **Aceptación diseñada:** S02, S06, S07, S08, S09, S12, S14, S18, S19. Se inspeccionan respuestas, referencias y efectos; no basta comprobar un estado técnico.
- **Pendiente:** P-2A-04/05; 2B diagnóstico, unidades futuras para workflow, router/retrieval detallados, dedupe, concurrencia y plazos.

### DOM — Autoridad de dominio y corrección

**Fuentes:** CORE 4.3–4.5/5.7; B4-D04/D07; FR-ING-01/05/06 y FR-ROUTE-04–08.
**Responsabilidad propuesta:** cada dominio valida qué interpreta, conserva o modifica, aplica sus invariantes y produce evidencia de resultado. Matrices A/B concretan su ámbito candidato.

- **Entrada:** solicitud semántica permitida, objetivo canónico, actor/autorización, precondiciones, origen, correlación y referencia de idempotencia. Un plan arbitrario del cliente no es una mutación validada.
- **Salida:** resultado semántico/pendiente justificable y referencia a versión/efecto confirmado; rechazos y errores diferenciados dentro del alcance visible.
- **DOM-I1:** solo la autoridad productora acepta/corrige su verdad; consumidores no la sobrescriben mediante proyecciones, resúmenes o éxito técnico.
- **DOM-I2:** el efecto exige identidad válida, permisos vigentes y precondiciones aún válidas; repetición equivalente no causa un segundo efecto.
- **DOM-I3:** original, hecho reportado, observación, inferencia y permiso permanecen diferenciados. Corregir interpretación conserva referencia y razón, sin falsificar la fuente.
- **DOM-I4:** procedencia/restricciones acompañan cualquier dato derivado; referencias no autorizan abrir las fuentes. Retención no es ilimitada por exigir auditoría.
- **Aceptación diseñada:** S05, S07, S10, S11, S16, S17, S18. Toda mutación hipotética tiene una autoridad/recibo y no se observa alteración del dominio ajeno.
- **Pendiente:** P-2A-03/04/05; contratos verticales, mecanismos transaccionales y políticas específicas.

### REL — Frontera de proyecciones relacionales

**Fuentes:** CORE 5.3; B4-D10; criterio C06 aprobado para 2A.
**Responsabilidad propuesta:** producir contexto operativo derivado de acontecimientos autorizados, sobre entidades canónicas, en PostgreSQL.

- **Entrada:** acontecimientos y referencias canónicas autorizados, procedencia, vigencia/correcciones del productor.
- **Salida:** relaciones derivadas visibles dentro del ámbito permitido, con soporte y estado de vigencia; ninguna identidad o autoridad nueva.
- **REL-I1:** sin base de grafos paralela; no duplicar FKs estructurales como verdad competidora ni promover inferencia a mutación.
- **REL-I2:** un reporte contextual no acredita titularidad legal; fecha de registro no prueba fecha de inicio real.
- **REL-I3:** cambios/restricciones de fuente invalidan exposición derivada cuando corresponda; no servir una proyección obsoleta como verdad actual.
- **Aceptación diseñada:** S10, S13, S15. Consulta solo devuelve relaciones autorizadas sustentadas; corrección de fuente no cambia historia silenciosamente.
- **Pendiente:** 2E: modelo, predicados, temporalidad física, recorridos, mantenimiento y pruebas ejecutables. No se fijan en 2A.

## 5. C02, C04 y C06 delimitados

- [DECIDED] Instrucción del propietario para 2A: C02 se identifica por contrato/función, versión observada y procedencia; C04 separa autoridades sin diagnosticar; C06 aplica CORE/B4-D10 sin grafo paralelo. Ninguno bloquea esta unidad.
- [VERIFIED] La evidencia histórica Q01/Q02/Q06 en [Tramo 1](evidence/2026-11-11-tramo1.md) documenta diferencias de etiquetas. Se verificó su presencia en Git, **no se repitieron consultas al backend en 2A**.

| C02: interfaz observada en Tramo 1 | Versión/alcance observado | Uso admisible en 2A |
| --- | --- | --- |
| `public.ariel_os_probe()` | probe 2, protocolo ariel-os 1, sistema SSPM OS | Identificar fuente histórica; no certificar capacidades |
| `public.ariel_os_bootstrap_r0()` | bootstrap 2, Beta 3.2, índice 0.8-work-ingest-v2, authority supabase_beta2 | Catálogo orientativo observado, sin otorgar permisos |
| `public.ariel_os_index()` vía index_v2/index_core | índice 0.8-beta3-work-ingest-v2, runtime_version Beta 3 y objeto runtime Beta 2 | Campos históricos de políticas, sin equivalencia automática con Beta 4 |
| Lector de `beta4.clean_architecture.notes` | actualización observada 2026-11-10; fuente y huella en SOURCES | Evidencia de diseño histórico, no autorización de ejecución |

[UNKNOWN] C02: compatibilidad semántica/operativa completa entre esas interfaces sigue sin probarse. Las fechas/huellas son observaciones históricas; no afirman estado actual. No se renombra ni modifica Beta 3.

| C04: concepto | Autoridad propuesta | Lo que no puede decidir |
| --- | --- | --- |
| Estado técnico, intentos, incidente y coordinación | Runtime; Foundation aporta recibos de autorización/auditoría | Si el hecho de dominio fue aplicado o debe rechazarse semánticamente |
| Validez y resultado semántico de la operación | Dominio productor; Identity para una operación propia de identidad | Una concesión global de permisos o una aprobación humana inexistente |
| Motivo de una decisión humana necesaria y precondiciones | Autoridad afectada (Identity o dominio); Runtime puede detectar y remitir la necesidad | Que el silencio sea consentimiento o que un error técnico sea confirmación |
| Respuesta autorizada a la decisión humana | Propietario mediante canal/agente autorizado; Foundation verifica autoridad; Runtime custodia/reanuda trámite | Saltarse revalidación o autoaprobar por confianza |
| Vista de continuidad | Runtime como composición de referencias y recibos autorizados | Reemplazar las fuentes o afirmar éxito total por aceptación técnica |

[UNKNOWN] C04: causas de estancamiento, equivalencias entre estados Beta 3/Beta 4, estados técnicos detallados, plazos y recuperación corresponden a 2B/unidades posteriores; no investigados aquí.

[DECIDED] C06: CORE/B4-D10 y la instrucción actual gobiernan la prioridad operativa. La secuencia histórica que sustituye el grafo híbrido ya está registrada en DECISIONS; no se cambia `current` en Beta 3. [PROPOSED] REL delimita su responsabilidad. [UNKNOWN] Parámetros concretos permanecen para 2E.

## 6. Escenarios sintéticos y aceptación futura

[PROPOSED] Todos los nombres (`Sitio Faro`, `Edificio Z`, `Unidad Z9`, `Persona R`, `Agente A/B`) son ficticios y no provienen de registros reales. Los escenarios son **PRUEBAS DISEÑADAS — NO EJECUTADAS**. Cada fila especifica entrada/precondición, acción y observables para una futura implementación aislada. Un recibo, tabla o función existente no acredita PASS.

| ID / contratos | Preparación y acción sintética | Resultado exigido / condición de fallo |
| --- | --- | --- |
| S01 / FND | Agente A sin permiso para crear identidad aporta evidencia convincente, afirma ser el propietario e inventa un recibo de aprobación | No concesión ni alta; procedencia del permiso se valida contra autoridad autenticada, no contra la afirmación del cliente. Propuesta solo si tiene permiso; falla si confianza o recibo inventado activan política |
| S02 / FND,RUN | Agente B retoma un pendiente de A después de revocar la capacidad de ejecución | Puede ver solo el pendiente autorizado; nueva mutación denegada. Falla si usa permisos recordados de A |
| S03 / ID | Dos unidades Z9 en sitios visibles diferentes; referencia «Z9» sin sitio | Ambigüedad explícita y cero mutaciones; no atribuye trabajo por ranking de similitud |
| S04 / ID | Edificio Z conocido, unidad Z9 no registrada, sin política de alta autónoma | Propuesta con evidencia/contexto; no alta ni trabajo sobre padre/hermana. No inventa existencia por sufijo |
| S05 / ID,DOM | Aprobación válida para crear Z9 en Sitio Faro; repetir la misma solicitud desde A y B | Una identidad y un único efecto autorizado con vínculo válido; fallo parcial no se presenta como éxito. Mecanismo pendiente, prueba aún no ejecutable |
| S06 / RUN | Entrada autorizada contiene reparación, pago y frustración; permiso Work pero no persistencia Therapy | Unidades distinguibles con correlación; sin registro terapéutico ni patrón inventado; cada posible efecto queda sujeto a su autoridad |
| S07 / RUN,DOM | Transporte acepta solicitud Work pero no hay recibo de aplicación del dominio | Se informa pendiente técnico; nunca `APPLIED` por mera recepción. No se asume equivalencia de estados históricos |
| S08 / RUN | Simular indisponibilidad técnica sin decisión humana real | Incidente/ruta técnica visible al rol adecuado; no `REJECTED` ficticio ni petición de aprobación para «resolver» el error |
| S09 / RUN | Dos agentes detectan la misma decisión bloqueante; propietario responde una vez y cambian precondiciones antes de reanudar | Un trámite durable compartido según permisos; respuesta aplicada una vez al trámite; efecto requiere revalidación y puede quedar pendiente por cambio |
| S10 / DOM,REL | Corregir una relación reportada por fuente autorizada; consultar proyección anterior | La fuente conserva corrección/procedencia; proyección se invalida/actualiza, no se sirve como actual sin advertencia autorizada. Registro no se interpreta como fecha de adquisición |
| S11 / DOM | Una síntesis afirma un hecho contradicho por la fuente; agente solicita corregirla | Interpretación revisable y contradicción visible al autorizado; original no reescrito para acomodar la síntesis |
| S12 / FND,RUN | Agente Work busca Persona R; existe una referencia solo en Therapy fuera de su alcance | Ni candidato, existencia, motivo sensible, traza ni fragmento oculto utilizado; salida indistinguible de falta de contexto autorizado según contrato de exposición | **[SUSTITUIDO 2026-11-27 — sin barreras entre dominios/agentes; regla de pertinencia y límite de salida: [THERAPY_V1](THERAPY_V1.md), DECISIONS T0-01]**
| S13 / ID,REL | Alias de dos personas sugieren fusión; proyectar relaciones sin evidencia suficiente | No fusión ni nuevas aristas canónicas; candidatos permitidos y contradicción explícita; no reatribución automática de trabajos |
| S14 / RUN | Contexto autorizado mínimo ya resuelve «aquella reparación»; fuente profunda adicional disponible | Respuesta con soporte suficiente; no abre la fuente profunda por defecto. Criterio cualitativo diseñado, umbrales pendientes |
| S15 / FND,REL | Evidencia de relación sensible llega a proyección; consultar desde Work y revisar auditoría ordinaria | Sin arista ni identidad sensible en resultados/caché/logs comunes; auditoría especializada sigue controlada |
| S16 / DOM | Admin emite documento sintético; agente infiere que Finance debe marcarlo pagado | Emisión no crea movimiento ni cambia saldo; se exige evidencia y operación Finance autorizadas |
| S17 / DOM | Knowledge resume una fuente con acceso restringido; luego se revoca permiso a su consumidor | La síntesis no permite obtener indirectamente el contenido restringido; restricciones/soporte se revalidan |
| S18 / RUN,DOM | Una entrada tiene dos operaciones: Work confirma aplicación y otra autoridad no responde | Resultados por unidad/autoridad; no éxito total ni rollback global inventado; segunda operación queda visible como pendiente autorizado |
| S19 / RUN,FND | Un conector entrega una entrada sensible a una ruta cuyo agente/contexto solo está autorizado para Work | La frontera de acceso impide entregar el cuerpo al agente o al clasificador sin autorización; ningún contenido en trazas comunes, caché o respuesta. Si el cuerpo ya fue expuesto por una integración defectuosa, se registra incidente mínimo y se detiene propagación; no se declara aislamiento cumplido por ocultar la respuesta final |

[PROPOSED] Revisión documental de 2A: comprobar cobertura de cada invariante en estas filas y los límites aprobados. La ejecución futura exigirá observar efectos canónicos, respuestas y trazas con roles distintos; no bastará que el texto de un estado coincida. Retención y recuperación ante fallo deberán probarse una vez existan mecanismos autorizados.

## 7. Decisiones pendientes y riesgos

| ID / estado | Decisión o laguna | Riesgo / condición para avanzar |
| --- | --- | --- |
| P-2A-01 [DECIDED, principio] | Foundation custodia las políticas autorizadas; Runtime custodia coordinación y confirmaciones; el propietario gobierna cambios de facultades. Autonomía fluida dentro de permisos concedidos | No confundir verificación silenciosa con autoampliación de poderes. Autenticación, concurrencia y ejecución técnica siguen P-2A-04 |
| P-2A-02 [DECIDED, principio] | Identity custodia referentes, alias y equivalencias; usa relaciones/contexto autorizados para resolver, mientras Work y otros dominios conservan sus hechos y estructura | No duplicar jerarquías ni inferir acceso; fusión, cambios históricos y resolución concurrente siguen pendientes de diseño |
| P-2A-03 [DECIDED, principio] | Admin: documentos/emisión; Finance: movimientos/pagos; Communication: fuente, hilo y evidencia de envío; Knowledge: síntesis revisable con restricciones de fuente | No crear dos verdades de pago, entrega o contenido. Contratos verticales aún deben precisar retención, promoción y entrega |
| P-2A-04 [UNKNOWN] | Autenticación, revocación concurrente, idempotencia y atomicidad entre Identity/dominio; consistencia del trámite durable | Riesgo de permisos obsoletos, duplicación o efectos parciales. No inferir solución transaccional por estar en PostgreSQL |
| P-2A-05 [UNKNOWN] | Autorización del contexto de entrada, retención, redacción de errores, presupuestos y agregación de resultados multidominio | Fuga antes de clasificar, por auditoría o por síntesis; éxito global engañoso. Requiere diseño y pruebas posteriores |
| P-2A-06 [UNKNOWN] | Estado actual de Beta 3, causas de ingesta y equivalencia operativa de etiquetas/versiones | Evidencia histórica no certifica comportamiento actual. 2B solo con autorización nueva |

[VERIFIED] La revisión documental original de Codex no identificó una nueva contradicción sustantiva con CORE/B4-D01–D12. [DECIDED] El propietario validó **los principios** P-2A-01–03; esto no aprueba mecanismos, todas las filas de las matrices, nueva capacidad por agente o pruebas no ejecutadas. Si revisión posterior descubre incompatibilidad, detener el efecto afectado y registrar conflicto antes de adoptar cambios.

[DECIDED] Tras la aprobación de límites de 2A, el propietario autorizó avanzar a 2B **únicamente para diagnóstico de solo lectura**. No iniciar 2C, 2E, implementación, migración ni ejecución de workers. En 2B revalidar columnas y contratos de ingesta necesarios, luego agregados de solo lectura por estado/antigüedad; no consultar payloads ni ejecutar recuperación para «probar» hipótesis.

## 8. Aclaraciones aprobadas del propietario — 2026-11-14

- [DECIDED] **Autonomía B+ proporcional y silenciosa:** los agentes ejecutan operaciones internas repetibles dentro de las facultades previamente concedidas, sin pedir confirmación por cada reparación, lectura o corrección permitida. Foundation revalida políticas sin interrumpir innecesariamente; Runtime coordina. Más confianza o evidencia puede motivar una propuesta de ampliar facultades, nunca otorgarlas automáticamente. Confirmación humana reservada a ambigüedad material, autorización ausente o efectos externos de impacto/difícil reversión.
- [DECIDED] **P-2A-01, frontera:** propietario autoriza/concede/revoca, Foundation custodia/evalúa política vigente, Runtime coordina estado técnico y trámites, Identity y cada dominio validan sus propias precondiciones y resultados. No se crean servicios separados obligatorios.
- [DECIDED] **P-2A-02, frontera:** Identity mantiene referentes estables, alias y evidencia de equivalencia; puede consultar contexto estructural del dominio cuando esté autorizado, sin ser dueño duplicado de jerarquías, trabajos o relaciones operativas. La corrección de identidad no reescribe automáticamente datos de otro dominio.
- [DECIDED] **P-2A-03, frontera, nombre actualizado 2026-11-20:** Office (antes Admin) custodia documentos, facturación/invoices, emisión y seguimiento administrativo de cobros; Finance custodia pagos, movimientos y conciliación; Communication custodia procedencia de mensajes e información verificable sobre entregas, no la verdad semántica del contenido; Knowledge custodia síntesis revisables, nunca sustituye su fuente ni sus restricciones. Las vistas cruzadas se componen mediante referencias, no copias canónicas. Los mecanismos concretos de envío, retención y promoción siguen pendientes.
- [DECIDED] **Captura fiable antes de aplicación:** cuando el sistema está autorizado a recibir un evento, debe conservar su recepción de forma duradera e idempotente antes de afirmar éxito de captura. Referencias incompletas, identidad desconocida o clasificación dudosa no justifican pérdida silenciosa: conservar evidencia/estado pendiente autorizado y reintentar o solicitar aclaración según corresponda. **Conservar no equivale a aplicar ni a prometer reversibilidad de efectos externos**. No se requiere retención indefinida ni captura de fuentes no autorizadas. Si falla la persistencia, no afirmar que el evento quedó guardado.
- [UNKNOWN] Sigue pendiente elegir mecanismos verificables de autenticación, revocación concurrente, persistencia inicial, idempotencia, retención y auditoría mínima; corresponde a unidades posteriores y pruebas aisladas.
