# Ariel OS — Documento rector

**Subtítulo:** Puente contextual entre el mundo personal y el mundo digital  
**Destino:** `docs/beta4/CORE.md`  
**Versión:** 1.0 — visión fundamental aprobada por el propietario  
**Ámbito:** Todo el proyecto Ariel OS; esta edición se formaliza durante Beta 4  
**Estado:** Primer documento rector formal de todo Ariel OS, aprobado por el propietario el 11 de noviembre de 2026. Su formalización durante Beta 4 no restringe el alcance de la visión. No implica implementación, migración ni modificación de Beta 3.

> **ENMIENDA POSTERIOR DEL PROPIETARIO (2026-11-20, PRECEDENCIA SOBRE §7):** Ariel OS será un **sistema personal de un único propietario**. La segregación física o de acceso por dominio descrita en §7 **deja de ser una condición mínima inmediata**: Work, Office, Finance, Personal, Health y Therapy pueden coexistir en una sola instancia y compartir contexto cuando sea pertinente. Mantener autoridades semánticas, procedencia, protección frente a terceros y la regla de no introducir material sensible en hechos o documentos operativos por simple proximidad. La futura capacidad de aplicar aislamiento sigue **permitida**, pero es opcional y **no se implementa ahora**. No confundir esta revisión con autorización de datos reales ni con eliminar seguridad básica. El texto original se conserva como visión histórica anterior a esta decisión expresa. [Alcance actualizado](SINGLE_OWNER_DOMAIN_SCOPE.md).

> **Definición breve**  
> Ariel OS es un sistema personal que construye y mantiene una representación digital, evolutiva y corregible del mundo de su propietario, y actúa como puente contextual bidireccional entre ese mundo y los agentes y herramientas digitales autorizados.
>
> Su propósito es que las herramientas puedan comprender y utilizar el contexto pertinente sin exigir que el propietario vuelva a explicar constantemente su historia, sus relaciones, sus decisiones o sus reglas de trabajo.

## 1. El problema que queremos resolver

La vida de una persona produce información distribuida entre conversaciones, fotografías, correos, ubicaciones, calendarios, documentos, aplicaciones, experiencias recordadas y decisiones. Cada fuente conserva una parte, con distintos grados de precisión y disponibilidad. Quien necesita usar esa información suele tener que recordar dónde está, recuperarla, relacionarla e interpretarla manualmente.

Los asistentes digitales pueden razonar sobre una conversación, pero frecuentemente carecen de continuidad suficiente entre sesiones, herramientas y agentes. Incluso cuando un dato está almacenado, no necesariamente conocen sus relaciones, procedencia, significado, vigencia o las conclusiones que ya se habían alcanzado.

El costo para el propietario no es solo repetir datos: es **reconstruir una y otra vez el contexto necesario para colaborar**. Ariel OS busca reducir ese costo sin reemplazar el criterio ni la autoridad de la persona.

## 2. La experiencia que debe producir

El propietario interactúa de manera natural, sin seleccionar obligatoriamente un «modo», llenar formularios de contexto o preparar manualmente cada agente. Puede mencionar a una persona, una propiedad, una decisión pasada o una experiencia con referencias incompletas.

Ariel OS identifica qué parte del mundo personal resulta pertinente; recupera progresivamente antecedentes autorizados; distingue información conocida, ambigua e inferida; aplica los contratos correspondientes; y devuelve a la herramienta suficiente contexto para realizar la tarea. Cuando se incorpora información nueva, la clasifica, relaciona y persiste **solo si las reglas y autorizaciones lo justifican**.

El resultado buscado no es que una IA «lo sepa todo» ni que siempre responda con seguridad. Es que pueda continuar desde el estado contextual correcto, reconocer lo que ignora y pedir aclaraciones únicamente cuando hagan falta.

**Principio de experiencia:** el mundo del propietario no debe tener que adaptarse a la estructura interna de las aplicaciones; Ariel OS debe acercar las herramientas a ese mundo con la menor fricción razonable.

## 3. Qué es y qué no es

Ariel OS es simultáneamente:

- **Una representación contextual del mundo personal:** entidades, acontecimientos, relaciones, proyectos, experiencias, decisiones, conocimiento e interpretaciones, internas y externas.
- **Un sistema de continuidad:** conserva el estado pertinente y su evolución a través del tiempo, las conversaciones y los agentes.
- **Una capa de integración:** conecta fuentes y herramientas digitales sin depender de una sola aplicación o un solo modelo de IA.
- **Un mecanismo de interpretación gobernada:** aplica contratos para recuperar, clasificar, evaluar y actualizar la información, conservando procedencia, incertidumbre y autoridad.
- **Un puente bidireccional:** recibe información del mundo del propietario y devuelve contexto útil a herramientas capaces de apoyarlo, siempre dentro de sus permisos.

Ariel OS **no** es simplemente una base de datos, una memoria vectorial, un grafo, un chatbot, un repositorio de archivos o un plugin de una plataforma. Esas son posibles piezas de la solución. Tampoco pretende crear una copia perfecta de la persona, reproducir su conciencia, conocer toda la realidad ni decidir por ella.

El término «gemelo digital personal» describe parte de la idea, pero no debe imponerse como equivalencia exacta.

## 4. Principios irrenunciables

### 4.1 Continuidad independiente del agente

El conocimiento autorizado y el estado operativo relevante deben sobrevivir al cambio de conversación, sesión, proveedor o modelo. Ningún agente individual debe ser el único custodio de esa continuidad.

### 4.2 Contexto antes que acumulación

El valor no se mide por cuántos registros existen, sino por la capacidad de encontrar, relacionar, comprender y utilizar información correcta cuando es necesaria. Conservar fuentes y condensarlas son decisiones diferentes; la condensación no debe destruir sin justificación la posibilidad de reconstruir hechos y razones.

### 4.3 Procedencia y humildad epistémica

El sistema distinguirá:

- **Hecho reportado:** algo que el propietario u otra fuente afirma.
- **Observación:** algo registrado o directamente observable en la fuente.
- **Relación o patrón:** vínculo respaldado por evidencia suficiente, con alcance definido.
- **Hipótesis o inferencia:** interpretación provisional, nunca presentada como hecho establecido.
- **Decisión o preferencia:** elección explícita del propietario, con su vigencia y ámbito.

Debe conservar evidencia favorable y contradictoria, fuente, momento y nivel de certeza cuando sea pertinente. Una interpretación puede cambiar sin reescribir la fuente original.

### 4.4 Tiempo y corrección

Importa qué se sabía, cuándo se registró y, cuando corresponda, a qué periodo del mundo real se refería. Las correcciones deben poder rectificar el estado actual sin borrar injustificadamente la historia que explica cómo llegamos a él.

### 4.5 Dominios con autoridad clara, contexto interoperable

Work, Therapy, Personal, Health, Finance, Identity y otros dominios organizan responsabilidades y contratos, no representan «modos» que el propietario deba activar para que el sistema funcione.

Cada dominio posee autoridad sobre sus conceptos, operaciones y persistencia. El Runtime puede coordinar consultas entre dominios, pero **relevancia contextual no equivale a permiso de lectura ni de escritura**. Los datos sensibles no deben filtrarse a un dominio operativo por mera conveniencia.

### 4.6 Autonomía gobernada, no concedida por inferencia

El sistema puede avanzar hacia acciones de mayor autonomía bajo políticas explícitas, acotadas, revocables y auditables. Más evidencia puede justificar mejor una decisión; nunca otorga automáticamente nuevas facultades. La ambigüedad sobre identidad, pertenencia, causalidad o autorización no debe resolverse fabricando certeza.

### 4.7 Modularidad al servicio del propósito

Los componentes deben poder evolucionar o sustituirse sin destruir la semántica ni la continuidad. Ninguna tecnología se incorpora solo porque es novedosa. Toda decisión debe explicar qué necesidad funcional satisface y cómo se comprobará.

## 5. Capacidades esenciales

### 5.1 Ingesta y enrutamiento contextual multidominio

Una misma intervención puede contener varios hechos, necesidades, emociones, referencias y solicitudes. El Runtime debe poder descomponerla en unidades con procedencia común, detectar los dominios pertinentes y aplicar a cada unidad su contrato.

**Ejemplo:** «Terminé la reparación de 706A, todavía no me pagan y me frustra que se acumulen los pendientes» puede requerir trabajo completado en Work, factura y seguimiento administrativo en Office, y pagos acreditados exclusivamente en Finance y quizá contexto emocional en Therapy. Esto **no** autoriza automáticamente una escritura terapéutica ni una conclusión sobre patrones emocionales.

**Separación obligatoria de decisiones:** reconocer relevancia → recuperar contexto → interpretar según contrato → decidir si persistir → comprobar permisos → ejecutar o solicitar confirmación. Son etapas distintas.

### 5.2 Recuperación progresiva del contexto

Ante referencias incompletas, primero se recupera el índice o resumen mínimo que permita orientar la tarea. Solo si falta contexto se profundiza hacia entidades, relaciones, eventos, decisiones, evidencias y fuentes históricas. Debe priorizar precisión, pertinencia, costo razonable y ámbito autorizado.

**Rellenar huecos** significa localizar y relacionar información verificable; no inventarla. Si el contexto sigue siendo ambiguo, el sistema lo indicará o preguntará.

### 5.3 Identidad y relaciones

Personas, inmuebles, unidades, organizaciones, proyectos y otros referentes deben tener identidades estables donde sea viable. El sistema debe reconocer entidades desconocidas y homónimos; no inventar propiedades ni atribuir una unidad a un edificio solo porque su nombre parece compatible.

Las relaciones permiten responder preguntas operativas y reconstruir contexto entre entidades. Un grafo lógico puede expresarse como proyección relacional de acontecimientos en PostgreSQL; no obliga a adoptar una base de datos de grafos ni a duplicar relaciones estructurales que ya son canónicas.

### 5.4 Memoria reconstruible y conocimiento revisable

El sistema debe permitir regresar de una síntesis a sus fuentes cuando existan y sean accesibles, diferenciar registros originales de interpretaciones y conservar contradicciones relevantes. La retención de datos debe ser deliberada y gobernada; «guardar todo para siempre» no es un requisito indiscriminado.

Las búsquedas semánticas o vectoriales pueden mejorar el descubrimiento de información, pero no reemplazan la identidad, procedencia, permisos ni verdad canónica.

### 5.5 Procesamiento confiable de acontecimientos

La información aceptada por la ingesta debe terminar aplicada, rechazada con motivo explícito, o esperando una decisión humana identificable; los fallos técnicos deben ser detectables y recuperables o escalables. No deben existir registros silenciosamente abandonados en estados transitorios. La reejecución debe ser idempotente para evitar duplicaciones.

### 5.6 Confirmaciones compartidas y proporcionales

Si una decisión impide avanzar en la tarea actual, debe plantearse en el momento oportuno. Si puede esperar, pasa a una cola persistente compartida entre agentes. No contestar nunca equivale a consentimiento. Una decisión resuelta no debe preguntarse repetidamente.

### 5.7 Acción con límites explícitos

El sistema debe distinguir **comprender** de **actuar**. Conocer un contacto, una cuenta o un historial no concede permiso para enviar mensajes, modificar saldos, cambiar registros sensibles o tomar decisiones por el propietario. El Runtime debe comprobar capacidades, contexto, alcance y aprobación cuando corresponda, y conservar trazabilidad de las acciones realizadas.

## 6. Arquitectura conceptual, sin imponer tecnologías

1. **Fuentes del mundo personal:** conversaciones, archivos, correo, fotografías, calendarios, registros externos y relatos del propietario; cada una con cobertura y fiabilidad propias.
2. **Ingesta y normalización:** recibir entradas, conservar procedencia, identificar unidades de información y validar requisitos.
3. **Runtime contextual:** descubrir intención, seleccionar contratos y dominios, coordinar Progressive Retrieval, resolver ambigüedades y verificar permisos.
4. **Autoridades de dominio:** mantener el estado canónico de sus conceptos y aplicar sus reglas de interpretación y persistencia.
5. **Representaciones auxiliares:** índices, proyecciones de relaciones, búsqueda semántica, resúmenes y vistas; útiles pero reconstruibles a partir de autoridades cuando resulte posible.
6. **Interfaz para agentes y herramientas:** exponer capacidades autorizadas para consultar, interpretar, proponer, actuar y devolver resultados con procedencia y límites.
7. **Gobierno transversal:** identidad del propietario y de cada agente, permisos, aislamiento, auditoría, correcciones, políticas de retención y revocación.

Estas son **responsabilidades funcionales**, no necesariamente siete servicios, procesos o bases independientes. Beta 4 debe elegir la implementación más simple que satisfaga los contratos demostrables.

## 7. Seguridad, privacidad y límites de exposición

Ariel OS puede concentrar una representación altamente sensible de la vida de su propietario. La segregación por dominios responde, entre otras cosas, a la necesidad de impedir acceso indiscriminado y propagación de datos sensibles.

El desarrollo inicial **no necesita resolver por completo la futura comercialización o un modelo multiusuario**. Beta 4 está diseñado primero para un propietario. Sin embargo, el aislamiento de dominios, la autorización por agente/operación, la separación entre lectura y escritura, la revocación y la auditoría son condiciones mínimas desde el comienzo; no deben aplazarse en nombre de una revisión de seguridad futura.

Antes de cualquier exposición pública, acceso de terceros amplio o ampliación del alcance, hará falta una fase específica de modelado de amenazas, endurecimiento, pruebas y revisión de seguridad. La existencia de ese trabajo futuro no convierte en opcionales las restricciones básicas actuales.

## 8. Requisitos de éxito observables

Se considerará que Ariel OS se acerca a la visión cuando pueda demostrar, con escenarios y pruebas:

1. **Continuidad entre agentes:** un segundo agente retoma una tarea con el contexto permitido sin reconstrucción manual completa.
2. **Referencias incompletas:** «aquella reparación» o «lo que hablamos de mi mamá» activa recuperación apropiada y no una suposición infundada.
3. **Mensajes multidominio:** una sola entrada se clasifica en distintos ámbitos sin mezclar su autoridad ni escribir indiscriminadamente.
4. **Corrección explicable:** una hipótesis cambia ante evidencia nueva y conserva el motivo del cambio.
5. **Trazabilidad:** es posible explicar de qué fuente salió una afirmación relevante y cuál es su grado de certeza.
6. **Control efectivo:** un agente sin permiso no puede consultar ni modificar datos fuera de su alcance, aunque sean pertinentes para su tarea.
7. **Ingesta confiable:** no quedan eventos aceptados olvidados ni confirmaciones pendientes invisibles.
8. **Menor fricción:** disminuyen las explicaciones repetidas, los cambios manuales de modo y las correcciones de contexto evitables.

Las métricas concretas, umbrales y bancos de pruebas se definirán en especificaciones posteriores. No debe declararse una capacidad «implementada» solo porque exista una tabla o una función relacionada.

## 9. No objetivos de la primera etapa de Beta 4

- No migrar automáticamente datos reales de Beta 3 ni modificar su estado: se conserva como referencia de lectura durante la reconstrucción limpia.
- No replicar la conciencia o personalidad del propietario.
- No construir desde el inicio una plataforma comercial multiusuario.
- No almacenar indiscriminadamente todo el contenido de fuentes externas.
- No convertir modelos estadísticos, inferencias o patrones en hechos por defecto.
- No adoptar por obligación un motor nativo de grafos, una base vectorial separada o una arquitectura de microservicios.
- No crear autonomía no autorizada, ni exposición amplia de información personal.

## 10. Reglas para diseñar y revisar módulos

Antes de incorporar un componente, responder:

1. ¿Qué fricción o falla de continuidad concreta resuelve?
2. ¿Qué autoridad conserva el dato y qué otras pueden utilizarlo?
3. ¿Qué fuente o evidencia respalda lo que el sistema afirma?
4. ¿Qué ocurre si la información falta, se contradice o es ambigua?
5. ¿Qué puede consultar o ejecutar cada agente, y quién lo autorizó?
6. ¿Cómo se corrige, audita y revierte su efecto cuando corresponda?
7. ¿Cómo comprobaremos el comportamiento desde fuera del componente?
8. ¿Podemos resolverlo con una pieza más simple, sustituible y verificable?

## 11. Ruta de implementación coherente con esta visión

- **Tramo 1 — Continuidad del desarrollo:** repositorio privado, este documento rector, decisiones, fuentes, políticas, roadmap y handoff verificable entre Codex y Claude.
- **Tramo 2 — Contratos y autoridad:** delimitar modelo, entidades, dominios y Runtime; especificar enrutamiento multidominio, recuperación progresiva, ingesta y seguridad mínima. Revisar fallas de Beta 3 sin reutilizar datos personales en entornos de prueba.
- **Tramo 3 — Fundamentos ejecutables:** instancia aislada, migraciones limpias de Foundation/Identity, pruebas sintéticas, permisos y observabilidad.
- **Tramos posteriores — Capacidades verticales:** implementar dominios y puentes con herramientas según escenarios de alto valor, medibles y autorizados. Integraciones como ubicación, tiempos y traslados necesitan contratos propios de privacidad y significado.

La prioridad no será abrir muchos dominios vacíos, sino desarrollar contratos que produzcan comportamientos comprobables y luego ampliar cobertura.

## 12. Definiciones para comunicar el proyecto

**Una frase:** Ariel OS es un puente contextual entre el mundo personal y el mundo digital.

**Treinta segundos:** Estoy construyendo un sistema que mantiene una representación digital de mi mundo —personas, relaciones, experiencias, proyectos, decisiones e historia— para que distintas herramientas e inteligencias artificiales autorizadas puedan utilizar ese contexto sin que tenga que explicarlo todo desde cero cada vez. No es solo memoria: conecta información, conserva cómo cambia y ayuda a que las herramientas se adapten a mis necesidades.

**Definición de ingeniería:** Ariel OS es una capa personal de modelado del mundo, continuidad contextual y coordinación de agentes, con autoridades por dominio, ingesta y clasificación multidominio, recuperación progresiva, procedencia verificable y ejecución sujeta a contratos y permisos.

---

**Regla final:** la arquitectura existe para servir a esta experiencia. No debe confundirse el avance técnico con el avance hacia la continuidad contextual útil, verificable y gobernada por su propietario.