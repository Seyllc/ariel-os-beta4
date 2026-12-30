# Continuidad de Therapy y Personal · plan de acción

30 de diciembre de 2026 · Dirección aprobada en T0-02. Detalles técnicos propuestos. [Therapy v1](THERAPY_V1.md) conserva los contratos y el orden de los gates. [Roadmap](ROADMAP.md) conserva el estado de entrega.

## Qué debe poder hacer otro agente

Retomar una pregunta abierta desde la última corrección válida, explicar qué evidencia la sostiene y ubicar lo que aún falta. Si el propietario ya describió una experiencia, la recuperación debe evitar que tenga que reconstruirla. Una pregunta de aclaración sigue siendo válida cuando hay dos episodios posibles.

## Responsabilidades

- Foundation conserva cada fuente, su procedencia y el recibo de procesamiento. Una recaptura técnica enlaza al original. No añade evidencia independiente.
- Therapy mantiene episodios, declaraciones y correcciones. Las etapas siguientes incorporan aplicaciones, hipótesis y vistas. Una idea ensayada en voz alta conserva su carácter provisional.
- Personal mantiene preferencias y objetivos expresos en P1. P2 sigue pendiente para rutinas y proyectos. Health conserva sus registros. En casos mixtos seguir X1 y referenciar por identificador cuando exista contrato. Una coincidencia temporal no acredita causalidad.
- El Observador puede señalar material pendiente dentro de su alcance. La escritura autónoma en Therapy sigue fuera de v1.
- Profile admite conocimiento reutilizable con fuente y sensibilidad. Verificar por separado admisión, contribución, recuperación y uso. Una corrección de un episodio obliga a revisar las conclusiones dependientes antes de reutilizarlas.
- EDL1 aprende prácticas de interacción. El piloto actual solo cubre agrupación de confirmaciones de horas de Work. Un aviso de revisión no autoriza ampliar ese alcance.

## Primer tramo ejecutable · mantenimiento de T1

0. Aplicar [VAL-01](FUNCTIONAL_REQUIREMENTS.md#val-01). Seguir en lectura un incidente real desde el original hasta el fruto. Contrastar estado técnico, procedencia, destinos pendientes y lectura vigente. Verificar si la brecha está en captura, contrato, ejecución o conciliación. Una recaptura terminada no demuestra que se pueda cerrar el original.
1. Revisar 042, 043, contratos instalados, pruebas T1 y descubrimiento de eventos de 078. Inventariar qué permiten localizar por fuente, clave de episodio y procedencia. Registrar brechas antes de proponer SQL.
2. Solo para las brechas identificadas, seleccionar casos de regresión relevantes. En PG17 aislado, reproducir una captura sin marca W6, un reintento idéntico, una recaptura admisible y una corrección. Usar únicamente fixtures sintéticos. Comprobar qué validación falla y qué queda pendiente tras cada paso.
3. Probar primero la ruta existente. Validar admisión antes de producir. Conservar intacta la fuente rechazada. Solo con autorización vigente para esa fuente, vincular la recaptura por referencia estable y comprobar que pertenece al mismo episodio. Nunca añadir W6 retroactivamente para eludir admisión.
4. Si falta localización, proponer una consulta R3 mínima por referencia estable y comprobación R4 del candidato. Ante dos candidatos, detener la asociación y conservar el pendiente. La semejanza del texto o del tema no basta para fusionar.
5. Conciliar por destino. Verificar la línea temporal y el recibo del productor antes de cerrar una obligación. Si queda otro destino pendiente, conservarlo. Un fallo parcial se reanuda desde el último paso verificado. No hacer cierres masivos.
6. Publicar la reproducción y el cambio mínimo en un PR separado. Si hace falta migración, seguir PAR-01, CI limpia y autorización para alojado. Ante regresión, detener la conciliación, conservar fuentes y recibos y volver a la ruta anterior de lectura.

**Salida exigida.** Registrar por caso el resultado esperado, el observado, la cantidad de episodios y declaraciones vigentes, los pendientes y el efecto de repetir la operación. Verificar técnicamente con los casos de [requisitos funcionales](FUNCTIONAL_REQUIREMENTS.md). Tras la entrega, comprobar en la siguiente oportunidad real que se recupera la corrección, se cuenta una sola ocurrencia y cada pendiente restante tiene un destino justificado. Sin evidencia dejar abierta la aceptación funcional. Un fallo de admisión no debe eliminar el relato ni promoverlo a evidencia.

## Tramos siguientes y frutos

1. **T2 · Inventario de herramientas.** Separar definición y uso. Mostrar por aplicación el contexto, momento de conciencia, resultado inmediato y seguimiento cuando existan. Un resultado desconocido queda pendiente. Probar con definiciones ficticias. El propietario elige cuáles copiar de Beta 3 antes de la carga real, de base a base y sin incluirlas en Git.
2. **T3 · Preguntas e hipótesis.** Mostrar episodios independientes a favor y en contra, evolución del respaldo calculado y reemplazos. Probar falta de evidencia, contradicción, límite de ocho activas y reactivación. Una explicación tentativa no se convierte en atributo de Profile por repetición.
3. **T4 · Comparación longitudinal.** Calcular vistas de patrones y disparadores con contraejemplos visibles. Definir umbral y ventana de contradicción reciente antes de implementarlas. Probar ambos lados del umbral y la retirada de una vista tras una corrección. Admitir evidencia insuficiente.
4. **T5 · Reanudación.** Recuperar progresivamente el último cambio, conclusiones vigentes, alternativas descartadas, herramientas y preguntas abiertas. Verificar en sesión limpia con otro agente. Medir preguntas repetidas evitables, correcciones omitidas y afirmaciones sin fuente frente a la misma prueba sin recuperación.
5. **EDL1 · Propuesta independiente.** Diseñar señales sobre la interacción, por ejemplo distinguir exploración verbal de una decisión. Especificar evidencia, contraejemplos, caducidad, revisión, revocación y prueba de utilidad antes de activar una ruta adicional. No transferir evidencia restringida a Work.
6. **Consumo.** El propietario recibe cronología de avances, estrategias y preguntas pendientes. El sistema puede evaluar si usó una corrección y evitó repetir una pregunta. Para consulta profesional, preparar solo un borrador privado con material seleccionado por el propietario y procedencia revisable, sin diagnósticos inferidos. Respetar las exclusiones de salida de cada dominio. Compartir requiere autorización específica y un canal permitido.

## Prueba integral sintética

Una persona relata dos veces el mismo suceso, corrige su explicación inicial y prueba una herramienta. Otro día refiere un resultado distinto. Un agente nuevo debe recuperar dos episodios, la corrección activa y ambos resultados. Debe indicar qué falta para sostener una generalización. Repetir la captura inicial no cambia el respaldo ni las salidas. Una petición de Office sobre otro asunto no revela ninguno de esos datos.
