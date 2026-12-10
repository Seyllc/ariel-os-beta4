# Profile — contrato fundamental y consumo (PRF-01)

**Estado:** [DECIDED — PRINCIPIOS; PROPOSED — DETALLES] Diseño de conversación del propietario 2026-12-09 CST, aprobado para avanzar (🟢, PR #117 fusionado). El propietario acepta abordar contrato, persistencia y recuperación y añade expresamente un contrato de uso de los frutos de Profile. Los detalles de este documento son propuestas para revisión, no autorización de SQL ni de uso de datos reales. Antecedente: PORT-01, PR #107 (pendiente de integración); [CORE](CORE.md), [FUNCTIONAL_REQUIREMENTS](FUNCTIONAL_REQUIREMENTS.md), [EDL1_DESIGN](EDL1_DESIGN.md). EDL1.2–1.4 en main y alojado, piloto EDL1.5 documentado en PR #116 pendiente de integrar; B1 restauración real comprobada.

## Principio invariante

Profile representa lo que el sistema entiende del propietario **en un momento y contexto determinados**, nunca define quién es. La persona cambia continuamente; no existe una personalidad canónica e inmutable que se modifica solo al detectar excepciones. Distinguir el tiempo del fenómeno/observación (cuando era pertinente, incluso instante o intervalo incierto) del tiempo en que el agente lo conoció/registró/revisó. Una nueva comprensión no supone cambio de persona y una antigua autodescripción no prescribe conducta actual. Preservar historia y corrección sin obligar a mantener indefinidamente datos retirados por el propietario.

**Principio de autonomía:** el conocimiento sobre el propietario aumenta la calidad de la asistencia, nunca la autoridad del asistente sobre él. Comprender no equivale a aprobar; disentir no autoriza imponer, manipular ni abandonar la asistencia pertinente. La respuesta puede expresar desacuerdo razonado y límites legítimos sin convertir una interpretación de Profile en veto ni permiso de actuación. La decisión del propietario prevalece dentro del contrato aplicable; los límites de seguridad y autorización no dependen de su perfil. [DECIDED — OWNER, 2026-12-09 CST].

## Contrato de representación

Identity mantiene identidad canónica; Personal mantiene hechos, gustos y objetivos declarados; Therapy conserva sus hipótesis e intervenciones clínicas/terapéuticas; Profile conserva comprensión contextual no clínica y puede proyectar referencias autorizadas a estas autoridades sin copiar su contenido. EDL1 aprende procedimientos y no identidad. Development gobierna cambios estructurales. No perfiles de terceros ni diagnóstico.

Separar observación literal/con fuente, autodescripción del dueño, interpretación, hipótesis provisional, patrón respaldado y síntesis. Un patrón sustentado no equivale a verdad universal; una autodescripción conserva contexto y fecha. Registrar agente, procedencia, alcance, evidencia favorable y contradictoria, incertidumbre, temporalidad, alternativas y revisiones. No convertir una inferencia en hecho ni confundir dos agentes que leyeron la misma fuente con dos pruebas independientes. Admitir discrepancia entre agentes sin exigir consenso; marcar si una hipótesis fue recuperada antes de una aportación. Nunca tratar la respuesta del usuario inducida por una hipótesis, o el texto generado por otro agente, como corroboración independiente sin distinguir esa dependencia.

## Contrato de consumo (cuarta pieza solicitada por el propietario)

Propósito: reducir fricción contextual, facilitar comprensión y personalización, sostener continuidad longitudinal entre agentes, y ayudar al propietario a reflexionar cuando lo solicite. No decidir por él, predecirlo como si el futuro fuera fijo, ni sustituir hechos, instrucciones expresas o contratos. La libertad de formular hipótesis no implica libertad de usar cualquier hipótesis.

El consumo combina **finalidad, pertinencia, categoría de evidencia, vigencia contextual y consecuencias**; no un porcentaje único de confianza. Antes de recuperar/usar, identificar propósito, dominio, alcance de la decisión y riesgo. Entregar el mínimo resultado pertinente con tipo, fecha, alcance, incertidumbre y procedencia; sin síntesis psicológica indiscriminada al bootstrap. No exportar material íntimo/terapéutico a Work, Office, Finance ni comunicaciones a terceros. Profile no crea permisos.

- Personalización de bajo impacto (tono, nivel de detalle, presentación, ejemplos y preguntas): permitir adaptación reversible y no manipulativa con evidencia pertinente; las hipótesis débiles solo orientan tentativamente, nunca cierran alternativas. La instrucción presente del dueño prevalece.
- Recuperación contextual (ayudar a entender referencias y antecedentes): puede sugerir qué información consultar o qué preguntar, no rellenar hechos desconocidos ni anular lo que diga la persona. Contrastar cronología y dominio de origen.
- Reflexión personal solicitada: mostrar interpretaciones como tales, con alternativas y contraevidencia; permitir inspección, corrección, desacuerdo, retiro y exclusión de uso. Una impresión sensible no solicitada no se introduce automáticamente.
- Cambio operativo persistente, decisiones de dinero, salud, identidades, permisos, acciones externas o irreversibles: Profile no es autoridad ni permiso. Aplicar contrato del dominio y autorización que corresponda; si procede una mejora de procedimiento, proponer por EDL1 con su ciclo independiente. No negar oportunidades, servicios o autonomía por una inferencia de personalidad, ni manipular con información íntima.

Ejemplo ficticio: una preferencia por explicaciones técnicas puede ajustar longitud de una respuesta; no puede justificar ignorar la petición actual de brevedad. Una hipótesis de impulsividad no permite rechazar una decisión financiera que el propietario autoriza, ni convertirla en hecho. Para una inferencia incierta, es mejor abstenerse de usarla que exigir confirmación de todas las observaciones.

Separar interfaces propuestas de contribución, consulta interna, consumo contextual y control del dueño; promover contrato tipado de propósito e impacto, filtros por dominio/pertinencia, referencias/versiones y trazabilidad proporcional al impacto (no registrar texto íntimo duplicado ni cada palabra de bajo riesgo). Registrar el uso material cuando influya en una propuesta o decisión, con fuente y versión. Disponer de exclusión/retirada efectiva también en futuras proyecciones. El servidor puede validar permisos, clasificación y referencias; no puede garantizar intención ni controlar toda inferencia que un modelo haga después de leer datos. Reducir exposición y probar comportamientos; no prometer control semántico perfecto.

## Tramos de desarrollo propuestos

PRF-01 contrato fundamental: temporalidad y separación de autoridad, categorías, límites y contrato de consumo como parte del diseño desde el inicio.
PRF-02 persistencia: véase [PROFILE_PERSISTENCE](PROFILE_PERSISTENCE.md), modelo candidato: observaciones, hipótesis, relaciones con evidencia, revisiones y controles del dueño. Diseñar validez temporal y tiempo de conocimiento, dedup por fuente y dependencia; fijar modelo físico y permisos después de revisión.
PRF-02L aprendizaje y consolidación: véase [PROFILE_LEARNING](PROFILE_LEARNING.md), distingue nivel epistémico de conducta, explicaciones e intensidad contextual; conserva alternativas y desconocidos sin graduación a hecho ni permisos. Cierra criterios semánticos antes de definir categorías/fuentes y diseño físico.
PRF-03 recuperación progresiva: proyección actual y consultas históricas con contexto/propósito, presupuesto de información, procedencia y ausencia explícita de conocimiento; no carga universal.
PRF-04 consumo gobernado: implementar interfaces de uso según propósito, restricciones y trazabilidad; no permitir que PRF-03 habilite uso productivo de Profile antes de cerrar este contrato. Separar lecturas de introspección y contexto disponible para una decisión. Implementar pruebas sintéticas y revisión.
PRF-05 piloto natural multiagente con datos reales solo tras autorización. Inicialización mínima, no llenar desde memorias o conversaciones históricas sin consentimiento y política de importación; preservar límites de fuentes. No fabricar descubrimientos ni puntuar agentes por cantidad de hipótesis.

## Pruebas de aceptación propuestas

- Reconstruir comprensión de un mismo tema en dos tiempos de conocimiento, y diferenciar cambio del propietario de corrección del agente; preservar incertidumbre en fechas.
- Dos agentes aportan distintas perspectivas; repetición o paráfrasis de una fuente no multiplica evidencia. Contraevidencia y retiro afectan la proyección sin adulterar la historia que deba conservarse.
- Una preferencia provisional permite un ajuste reversible y deja de dominar ante petición actual; una hipótesis negativa no bloquea operación autorizada. Ante una decisión lícita y autorizada que contradice una interpretación del perfil, el agente puede explicar su desacuerdo sin atribuirse control sobre la decisión ni retirar asistencia pertinente; los límites de seguridad se evalúan por el contrato, no por el perfil.
- No se confunde inferencia con hecho ni con permiso, ni se expone material íntimo a un mensaje operativo. Profile no modifica horas, facturas, tratamiento, identidades, políticas ni contratos.
- Perfil vacío arranca sin inventar atributos y no exige entrevista; se puede corregir, consultar y excluir del consumo una hipótesis. Una instancia independiente no recibe datos ni preferencias del propietario original.
- Relevancia, coste de recuperación, sesgo autocumplido, dependencia entre agentes y respeto a decisiones del propietario evaluados con escenarios adversariales; después piloto natural sin inducir aprendizaje.

Pendiente de definición con el propietario: clasificación de usos y controles específicos, qué clases de conocimiento conviene representar, mecánica de consolidación y fuentes admisibles según PRF-02L, límites de retención/visibilidad, trazabilidad proporcional y mecanismos de corrección. No implementar aún ni modificar Supabase.
