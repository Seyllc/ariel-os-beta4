# Portabilidad de Ariel OS — Profile y Development

**Estado:** [PROPOSED] Registro de visión del propietario y propuestas arquitectónicas para revisión (2026-12-08, America/Chicago). El propietario pidió documentarlas en Git; no autorizó distribuir, aprovisionar instancias, alterar contratos ni iniciar SQL.  
**Fuentes:** conversación del propietario con ChatGPT posterior a EDL1.1; [CORE](CORE.md), [SINGLE_OWNER_DOMAIN_SCOPE](SINGLE_OWNER_DOMAIN_SCOPE.md), [EDL1_DESIGN](EDL1_DESIGN.md), [auditoría de paridad](evidence/2026-12-08-parity-audit.md), [HEALTH_PERSONAL_V1](HEALTH_PERSONAL_V1.md), [THERAPY_V1](THERAPY_V1.md), FR-AUT/CON/ING/ROUTE/RETRIEVAL y PAR-01.

## 1. Motivación y alcance expresados por el propietario

- Varias personas han expresado interés en probar algo similar a Ariel OS. El propietario considera compartir betas privadas; no describe todavía un servicio público, comercial ni multiusuario.
- La instalación actual evolucionó junto a su propietario y sus agentes; el propietario conoce las limitaciones y sabe intervenir. Un usuario nuevo no dispone de ese historial, ese conocimiento técnico ni las preferencias ya aprendidas.
- **Inicialización e instalación:** no son los obstáculos prioritarios de un primer piloto pequeño: el propietario podría asistir manualmente a cada persona una vez. Automatizar el setup cobra importancia para una distribución más amplia.
- **Seguridad y autonomía:** el propietario considera valiosos los límites de propietario único, RLS y control de la información compartida por el usuario. Esa opinión no equivale a una auditoría de seguridad de distribución. No cambiar el alcance single-owner ni exigir multi-tenancy; cada instalación debe tener su propio propietario y credenciales, con información segregada entre instalaciones.
- **Personalización — primera necesidad:** una representación contextual del propietario que permita a los agentes conocerlo, incluso sin memoria de años de conversaciones, y compartir interpretaciones emergentes antes de llevarlas al usuario.
- **Personalización — segunda necesidad:** proporcionar a cada propietario flexibilidad para ajustar sus reglas, modificar capacidades y crear dominios propios mediante una metodología de desarrollo controlada, sin depender de que el creador de Ariel OS sepa anticipar todas las necesidades.
- El objetivo es transmitir una arquitectura capaz de evolucionar con otra persona, no clonar la realidad del primer propietario.
- Para EDL1, el propietario distingue que la capacidad espontánea de descubrir patrones ya apareció antes de su formalización; lo que falta comprobar es si el comportamiento se conserva al implementar el procedimiento de persistencia. No forzar oportunidades de aprendizaje ni seleccionar artificialmente solo casos favorables: separar pruebas sintéticas, retrospectivas y observación longitudinal nueva.

## 2. Instancias independientes y preparación para un piloto privado

[VERIFIED] La auditoría 2026-12-08 verificó reconstrucción de esquema 001–059, siete grupos de huellas y 17 contratos; ninguna tabla de dominio sin RLS. El conector desplegado se comprobó funcionalmente equivalente a su código, no byte idéntico. En esa auditoría aún no se había probado la restauración de datos reales. Actualización 2026-12-09: B1 (061, PR #109 fusionado) completó primer respaldo real y prueba de restauración tabla por tabla de la instancia del propietario; no prueba todavía instalación o restauración independiente de otra persona. Véase [BACKUP](BACKUP.md) y [evidencia B1](evidence/2026-12-09-b1-backup-hosted.md). La reproducción del esquema no equivale a distribución lista, ni garantiza aislamiento o seguridad de otra instalación.

[PROPOSED] Distribuir una base limpia, con versión específica del núcleo y dominios iniciales elegibles, sin eventos reales, identidad del propietario original, preferencias, reglas privadas, hipótesis, ejemplos sensibles, historiales, llaves, secretos, ni dumps. El propietario de cada instancia tiene control directo de ella y del conector; la persona que ayuda a inicializar no retiene acceso por defecto. El registro Git que se entregue deberá estar depurado de material histórico y referencias privadas; no publicar a ciegas el repositorio de desarrollo. No compartir datos entre instancias ni sincronizar aprendizajes personales.

Antes de admitir a un tercero: preparar checklist de instalación manual reproducible, verificar configuración de una instancia distinta y permisos/credenciales independientes, comprobar ausencia de datos personales del creador, entorno de prueba separado, costos y responsabilidades, revocación y respaldo/restauración. Explicar qué permisos recibe cada cliente conectado y sus riesgos: RLS protege tablas según rol, pero no limita por sí sola las operaciones de un conector autorizado con privilegios. El conector actual autentica al agente, no demuestra criptográficamente la autoría del propietario en cada confirmación. Separar consentimiento del usuario para compartir información de la responsabilidad del diseño de impedir exposiciones accidentales. No abrir acceso común ni publicar sin revisión de seguridad y autorización específica.

No se ha definido número de participantes, fecha de entrega, licencia o modelo comercial. Ninguna beta ha sido entregada por este documento.

## 3. Profile — comprensión colaborativa del propietario

**Necesidad del propietario:** falta una representación de quién es la persona, no solo un catálogo de objetivos, hechos o acontecimientos. Los agentes deben disponer de un espacio para depositar interpretaciones que todavía están tanteando (gustos, preferencias, valores, tendencias, estilo, intereses, formas de expresarse), con más libertad para formular hipótesis antes de pedir validación al propietario. Otro agente puede descubrirlas y contribuir evidencia nueva, matices o contradicciones. Esto reduce la brecha entre un agente con historial conversacional externo y otro cuya única continuidad es la base.

[PROPOSED] Nombre provisional `Profile` (no Personality: abarca identidad contextual y comprensión, no define una personalidad total ni pretende replicar la conciencia). La frontera propuesta:

| Autoridad | Responsabilidad |
|---|---|
| Identity | Identidad canónica del propietario, personas, relaciones, referencias de lugar. |
| Personal | Hechos declarados, gustos, metas, acontecimientos, preferencias y circunstancias de vida. |
| Profile | Síntesis contextual del propietario y representaciones interpretativas no clínicas, provisionales o consolidadas, con evidencia y vigencia. |
| Therapy | Interpretaciones terapéuticas, episodios, hipótesis emocionales/causales, intervenciones; conservar sus reglas específicas. |
| EDL1 | Aprendizaje de procedimientos o comportamiento de agentes sujeto a autorización; no es un mecanismo para declarar verdaderas las hipótesis de Profile. |

No duplicar identidad, fecha de nacimiento, domicilio, gustos, metas ni historia existentes. Una proyección factual de Profile puede reunir referencias de sus autoridades, con calidad y fecha de vigencia; si falta una clase de dato, decidir qué dominio es su autoridad, no crear copias paralelas. El perfil inicial puede empezar mínimo, con desconocidos explícitos; se desarrolla en conversación natural, sin una entrevista exhaustiva obligatoria.

### Tres niveles propuestos

1. **Establecido:** dato expresamente aportado por el propietario o confirmado contra una fuente pertinente. La proyección muestra la referencia canónica y procedencia.
2. **Interpretación emergente:** hipótesis o impresión circunscrita, con autor/agente, fecha, contexto, afirmación precisa, evidencia disponible, alternativas, contraevidencia y estado provisional. Puede persistirse sin tener que interrumpir inmediatamente al propietario, si se ha autorizado el dominio y sus reglas de captura. No es un hecho.
3. **Comprensión consolidada:** interpretación respaldada por evidencia longitudinal independiente o validación explícita del propietario según el tipo de afirmación. Conservar distinción entre patrón observado y autodescripción confirmada; una corrección o cambio de contexto obliga a revisar. No convertir el patrón en etiqueta esencial o permanente.

Ejemplo ficticio: un agente nota que el propietario suele pedir explicaciones sobre cómo funciona una herramienta antes de usarla. Guarda una hipótesis de preferencia por explicaciones técnicas. Otro agente encuentra una interacción independiente que la contradice en situaciones urgentes; aporta la fuente, acota la preferencia al aprendizaje no urgente. No declarar que la persona es de una determinada forma solo por coincidir modelos, ni forzar una conversación sobre esa hipótesis.

### Disciplina mínima propuesta

- Persistencia flexible de hipótesis, **no** libertad para inventar evidencia, afirmar hechos, diagnosticar, etiquetar rasgos sensibles o actuar conforme a ellos sin autoridad. Un agente puede formular y revisar hipótesis pertinentes; no tiene que aprobarse a sí mismo ni crear una conclusión solo por suposiciones.
- Referencias a eventos originales, identificación del agente por el conector, revisión append-only, evidencia favorable y contradictoria, estados candidatos/revisados/respaldados/refutados/retirados. Los nombres y umbrales físicos son abiertos. Separar evidencia observada de interpretación retrospectiva; repetir la misma fuente con dos agentes no da evidencia independiente. Una coincidencia tras leer una hipótesis no equivale a descubrimiento independiente.
- Recuperación progresiva por pertinencia. No cargar indiscriminadamente todas las impresiones al arrancar ni exportarlas a mensajes, facturas u otros productos externos. No trasladar material clínico o íntimo a Profile o Work por proximidad; las interpretaciones clínicas pertenecen a Therapy. No inferir información sensible de terceros para construir perfiles. Proteger acceso, permitir consultar, corregir, retirar hipótesis y definir retención; no imponer conservación ilimitada.
- Profile puede informar una futura propuesta EDL1, pero el cambio de comportamiento debe seguir su propio ciclo y autorización. Una inferencia sobre el propietario no es una orden ni una política.

**Preguntas abiertas de diseño:** ¿qué atributos vale la pena representar y cuáles se quedan en Personal/Identity? ¿Cuál es el límite de hipótesis activas y criterio de relevancia? ¿Cómo se registra exposición previa del agente a una hipótesis, vigencia, deduplicación, contradicciones, y participación del propietario? ¿Cómo asegurar que la comprensión no se vuelva un sesgo autocumplido? ¿Qué es verificable por evidencia frente a lo que exige confirmación explícita? ¿Qué permisos, retención y revisión aplican a categorías íntimas? No fijar tablas/umbrales ni autorizar datos reales aquí.

## 4. Development — personalización estructural gobernada

**Necesidad del propietario:** formalizar estándares, metodología, criterios de diseño, contratos, pipelines y funciones para que personas nuevas puedan personalizar Ariel OS a su realidad. Deben poder configurar el sistema, adaptar Work a su oficio, crear un dominio que no existía en el sistema original y ajustar la estructura sin que los cambios se salgan de control. El propietario conoce el proceso de evolución desde Beta 3 y desea hacer accesible esa disciplina a quienes no tienen su profundidad técnica.

[PROPOSED] Nombre `Development` para un dominio/capa de control del desarrollo, distinto de Workspace personal. No es una autorización universal para alterar la base viva ni un ejecutor de SQL libre accesible desde el conector normal. Una experiencia de ajustes — inicialmente conversacional y después opcionalmente visual — debería ofrecer acciones claras a la persona, explicando sus efectos.

| Nivel | Tipo de cambio | Gobierno propuesto |
|---|---|---|
| 1. Configuración | preferencias, etiquetas, taxonomías y parámetros permitidos; reglas explícitas del propietario | funciones tipadas, versión/validación/auditoría, autorización según contrato; sin DDL |
| 2. Extensión funcional | adaptar Work a otro oficio, incorporar entidades/capacidades o nuevos dominios | propuesta con alcance, fuentes, contratos y pruebas; uso de plantillas y adaptadores seguros antes de personalizar código |
| 3. Arquitectura fundamental | datos canónicos, persistencia, seguridad, autorización, interfaz y Runtime | revisión avanzada, análisis de compatibilidad, migración versionada, pruebas aisladas, autorización separada; no modificar mediante una regla aprendida, cambio de etiqueta o prompt |

Ejemplos ficticios: un mecánico adapta Work a órdenes de reparación por vehículo; una persona dedicada a la música incorpora ensayos y composición; otra añade seguimiento de clases. Primero comprobar si una capacidad existente satisface la necesidad. Extender puntos previstos sin destruir conceptos ajenos; evitar crear un dominio por cada etiqueta o caso particular.

### Procedimiento candidato

1. Recabar la necesidad, investigar contratos y capacidades vigentes; clasificar tipo de cambio, alternativas, dependencias e impacto en datos e interfaces.
2. Proponer requisitos y alcance, con casos de aceptación, compatibilidad, autoridad de datos, modelado de riesgo, costos si existen y opciones de reversión/recuperación. No copiar implementaciones legadas solo porque existen: conservar funciones validadas y principios, no parches innecesarios.
3. El propietario autoriza la propuesta específica. No usar el consentimiento a otra acción, inferencias del perfil ni una aprobación de diseño como permiso para aplicar a producción.
4. Generar/editar contrato, configuración o migración en entorno aislado y rama/repo de esa instancia, no modificar directamente tablas canónicas a través del agente de operación.
5. Ejecutar pruebas de construcción limpia y regresión, integridad, idempotencia, RLS/permisos, captura/procedencia y compatibilidad con conectores. Migraciones con checkpoint/backup, prueba de recuperación según riesgo y PAR-01 cuando corresponda.
6. Revisar y autorizar integración/deploy; aplicar desde artefacto versionado, verificar efectos y registrar recibo, huellas y estado. Ante fallo técnico, detener/recuperar; no declarar éxito sin evidencia ni relajar controles automáticamente.
7. Mantener historial de decisiones, cambios, versiones/procedencia, tests, handoff y catálogo de capacidades actual. Permitir evolución aislada por propietario y evaluar compatibilidad de actualizaciones del núcleo sin sobrescribir personalizaciones locales.
8. Los agentes cargan las capacidades vigentes desde el índice y contratos. Development puede ofrecer funciones de propuesta/inspección de cambios y gestión de configuración autorizada; el canal privilegiado de desarrollo/deploy se diseña aparte si se necesita. No incorporar DDL arbitrario a `public.ariel_os_connector` ni ampliar permisos implícitamente.

Invariantes a conservar: autoridad del propietario, evidencia original inmutable, separación de hechos/interpretación/permiso, enrutamiento por pertinencia, semántica de dominios, integridad referencial, recuperación, seguridad y trazabilidad, estados técnicos no confundidos con confirmaciones humanas, idempotencia y compatibilidad. El propietario puede querer cambiar una decisión fundamental en su instancia; eso requiere un procedimiento explícito diferente de la configuración cotidiana.

### Fricción de la verificación y automatización del desarrollo — 2026-12-13 CST

[DECIDED — OWNER, NECESIDAD] El propietario identificó durante RV1 que incluso cambios pequeños ya consumen un tiempo considerable por el proceso de paridad, huellas, hashes, pruebas, respaldos y revisión. Solicitó conservar este hallazgo como base para el diseño futuro del dominio Development. El costo actual es una observación cualitativa, no una medición ni evidencia de que sobren controles.

[PROPOSED — ChatGPT, aceptado por el propietario para explorar] El cuello de botella ha pasado de construir funcionalidad a demostrar que un cambio no rompe las garantías existentes. Distinguir el costo inherente a la comprobación del costo accidental de orquestarla manualmente. **Reducir la fricción de cumplir los controles, no reducir los controles.** Development debería procurar automatizar el ciclo de validación reproducible (construcción limpia, regresión, huellas PAR-01, hashes, detección de discrepancias, respaldo/restauración cuando corresponda y registro de evidencia/checkpoints) para que los agentes concentren su atención en interpretar discrepancias, evaluar riesgos y diseñar soluciones, no en repetir rutinas mecánicas.

- Los resultados exitosos o fallidos deben mantener evidencia trazable, versión/commit probado y alcance; detener y escalar discrepancias, no convertir un fallo en PASS mediante excepciones silenciosas. No eliminar la revisión semántica, las autorizaciones separadas de fusión/despliegue ni los controles de producción.
- Explorar primero la reutilización y coordinación de CI, scripts PAR-01, herramientas B1 y contratos existentes. No crear un orquestador, motor de reglas ni infraestructura nueva sin demostrar la necesidad no cubierta.
- Medir, cuando se diseñe Development, tiempo/costo manual evitable frente a tiempo de ejecución necesario, repetibilidad y calidad de detección, sin incentivar recortar pruebas. Caso inicial de referencia: RV1 y su revisión en PR #137 (sin incorporar reglas ni datos personales).

Así, Ariel OS aplica a su propio desarrollo el mismo principio que persigue para la vida del propietario: liberar atención de la fricción repetitiva sin sacrificar precisión ni autoridad. Esta nota **no autoriza iniciar Development, desplegar cambios, variar prioridades ni modificar los gates vigentes**.

### Development — autonomía e interoperabilidad (diseño conceptual, 2026-12-13 CST)

[DECIDED — OWNER] Empezar el diseño de Development por el proceso propio de Ariel OS y utilizarlo como piloto de autonomía gobernada. El propietario optó por diseñar capacidad de preparación y ejecución de cambios en alcance autorizado (no solo coordinación/supervisión), sin iniciar implementación. Un agente no amplía por sí mismo su autorización; ante un bloqueo fuera del alcance, preservar progreso y solicitar decisión. Medir tanto la capacidad de avanzar como el reconocimiento correcto de los límites.

[DECIDED — OWNER] Distinguir proyecto (objetivo o producto), tramo (unidad de autorización con criterios de aceptación), tarea (unidad de ejecución). Formalizar el tramo como contrato versionado; Git conserva autoridad sobre diseño/código, Foundation sobre identidad/confirmación del propietario y Development sobre estado, coordinación y evidencias del proceso. Las mecánicas físicas y el canal privilegiado siguen pendientes. No transformar la aprobación del diseño en permiso para desplegar.

[DECIDED — OWNER] Estandarizar el **proceso de transformación y la interoperabilidad**, no las posibles aplicaciones o tipos de dominio. No intentar anticipar todos los usos futuros ni imponer un catálogo de perfiles funcionales para cada oficio. Dar libertad de diseño dentro de los límites de impacto autorizados, contratos, seguridad e integridad. Evaluar las garantías técnicas sin confundir confianza en un agente con autorización ilimitada.

#### Bus de comunicación entre dominios — inicio de formalización (diseño, no implementación)

[DECIDED — OWNER] Formalizar ahora el concepto de un canal transversal de baja fricción y potencial alta velocidad para comunicar componentes y dominios futuros, incluidos dominios que otros propietarios puedan crear. Diferir la construcción física hasta que una necesidad medible de volumen, latencia o concurrencia la justifique; no imponer un broker, worker, LLM, tecnología de transporte ni esquema nuevo en esta fase. El productor no debe conocer previamente a todos los posibles consumidores. Que los componentes autorizados puedan descubrir/escuchar el canal no implica que deban recuperar, procesar o acceder indiscriminadamente a todos los mensajes.

[VERIFIED — GIT, fuentes técnicas] Los mecanismos actuales de Beta 4 ya ofrecen base semántica: `foundation.event` (001, procedencia), `foundation.capability` (020, contratos y consultas), `foundation.domain` y `foundation.area_effect` (022, descubrimiento y efectos declarados), F4 (056–058, contrato y llamada), EU1 (060, efectos de captura) y contratos específicos Identity, Work, Office, Finance, Therapy, Health, Personal y Profile. Son mecanismos reales; su existencia no demuestra un bus universal de alta velocidad ni garantiza que todos los dominios tengan las mismas dependencias. RV1-01 define autodescripción/estado; EDL1 y Profile conservan autoridades y permisos propios. Recuperar estas piezas antes de diseñar estructuras adicionales.

[DECIDED — OWNER; PROPOSED — taxonomía inicial] Separar semántica de comunicación de su mecanismo físico. Cuatro formas candidatas para precisar:

- Consulta: solicitar información a su autoridad mediante un contrato de recuperación; no duplicar el estado canónico.
- Publicación: anunciar un hecho registrado o cambio de estado a consumidores pertinentes, sin exigir que el productor preconozca a cada consumidor. Acontecimiento informado no concede autorización ni obliga a actuar.
- Solicitud de acción: pedir a otra autoridad una operación; el receptor comprueba identidad, alcance, contrato, vigencia y permiso, y puede aplicarla, rechazarla o esperar una decisión.
- Recibo: resultado verificable de una solicitud, con vínculo a la solicitud original y evidencia cuando proceda. Distinguir recepción técnica de efecto canónico.

[DECIDED — OWNER] El bus debe facilitar desacoplamiento, no convertirse en segunda base de datos canónica: transportar información necesaria o referencias con procedencia; la autoridad de cada significado y su persistencia continúan en el dominio productor. La publicación no altera autorizaciones y una consulta no debe otorgar permiso de escribir. La pertinencia/protección de datos privados y la revisión de salidas externas siguen aplicándose. Mantener Progressive Retrieval y el principio de autodescripción: contratos y enlaces a información suficiente para descubrir qué consultar después, no volcar todos los mensajes al bootstrap.

[PROPOSED — pendiente de revisión] Definir una envoltura semántica común (identidad de mensaje y productor, tipo de comunicación, contrato/versión, alcance y destino si corresponde, referencia canónica, momento/procedencia, correlación de solicitudes/recibos). Campos mínimos por tipo y formato físico aún sin decidir. Las publicaciones no necesitan un destinatario individual; las solicitudes de acción sí necesitan autoridad destinataria identificable. Una lectura de consulta no se obliga a pasar físicamente por un bus asíncrono: usar el mecanismo más simple. No almacenar el texto completo por defecto cuando una referencia suficiente conserva el significado.

[OPEN] Siguiente decisión de diseño: determinar qué hace que un mensaje sea publicable (p. ej., semántica registrada y referencia canónica) y distinguir anuncio, evidencia original y orden; después reglas de descubrimiento/consumo, filtrado y autorización, deduplicación, bucles, reintento/recibo, concurrencia, orden por agregado cuando sea necesario, retención y contratos/versionado compatibles con dominios desconocidos. Definir medidas de necesidad de un transporte nuevo; no prometer latencia, entrega exacta o orden global sin prueba. Los cuatro tipos y la envoltura son propuestas de formalización, no funciones implementadas ni autorización de despliegue.

**Preguntas abiertas:** modelo de configuración declarativa y extensión de dominios, plantillas mínimas, catálogos y contratos tipados, relación Git/BD por instalación, estrategias de upgrade y resolución de divergencias, rollback/restauración, permisos del canal privilegiado, límites de cambios no técnicos, discovery y versionado de capacidades. No crear código o UI en esta fase.

## 5. Tres ejes de evolución, no tres duplicados

| Componente | Qué evoluciona | Límite |
|---|---|---|
| Profile | Comprensión contextual de la persona | Interpretar no autoriza a actuar; mantener incertidumbre y procedencia |
| EDL1 | Comportamiento y procedimientos de los agentes | Regla autorizada, temporal, evaluada, revocable |
| Development | Configuración, contratos y capacidades del sistema | Cambios estructurales por procedimiento controlado y autorización |

Ejemplo ficticio integrado: Profile detecta un interés recurrente por prácticas musicales; EDL1 propone adaptar la forma de organizar recordatorios si el propietario lo autoriza; Development propone añadir una capacidad específica si realmente hace falta. Ninguno activa automáticamente al otro. La arquitectura evoluciona sin depender de un agente específico y sin pretender predecir toda la vida del propietario.

## 6. Continuidad de desarrollo y condiciones de aceptación propuestas

- EDL1.1 está documentado en main (PR #106, #110 criterios y validación, #111 revisión de persistencia) pero EDL1.2–5 aún no están implementados al momento de esta nota. Primero persistencia y pruebas; solo después de desplegar y autorizar piloto cabe observar aprendizaje longitudinal natural. No usar tiempo transcurrido sin implementación como evidencia.
- Profile y Development son **líneas de diseño nuevas** de alta relevancia para portabilidad. No se afirma que sean requisito bloqueante para todo futuro uso personal ni se fija su orden sin revisión. No se cambia el roadmap operativo ni se abre otro tramo de implementación.
- Antes de distribuir, distinguir piloto privado asistido de eventual distribución amplia: la automatización de setup se pospone como requisito masivo, no la reproducibilidad, el aislamiento ni el control del propietario.
- Pruebas de aceptación futuras (sintéticas): dos agentes contribuyen contraevidencia sin duplicar conocimiento; una hipótesis no confirmada no cambia hechos ni permisos; dueño nuevo empieza con perfil vacío/propio; ajuste tipado no cambia CORE; nueva capacidad se registra y se recupera por contrato; una extensión inválida no llega a producción; una instancia puede actualizarse/restaurarse sin contaminar otra; credenciales del creador no acceden a la instancia de otro propietario sin consentimiento y provisión deliberada.
- [UNKNOWN] No hay implementaciones, pruebas técnicas ni autorizaciones de distribución para Profile/Development. Documentar estas ideas no modifica la base alojada, no abre cuotas ni gastos, no altera Beta 3, no entrega una beta y no autoriza publicación.
