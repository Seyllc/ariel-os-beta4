# Therapy v1 — diseño (sin migraciones)

**Estado:** PROPUESTO para revisión del propietario. Decisiones adoptadas en [DECISIONS T0-01](DECISIONS.md). Ningún dato terapéutico real va en Git: este documento describe estructura y reglas, no contenido.

## Propósito

Therapy guarda lo que el propietario cuenta de su vida interior y lo que se aprende de ello, para que cualquier agente retome el trabajo terapéutico sin empezar de cero. **El éxito se mide por cambios en su vida** (más reacciones reconocidas antes o durante, menos impulsos que terminan en conducta), no por lo rico que se vuelve el modelo. Un sistema que analiza muy bien puede alimentar la rumiación en vez del cambio.

## Lo que enseñó Beta 3

- Generar hipótesis era más barato que respaldarlas: la mayoría de las hipótesis activas no tenía evidencia enlazada y ninguna tenía una contradicción formal.
- La taxonomía de observaciones no se cumplió en la práctica (casi un tipo distinto por fila) y las «observaciones» eran síntesis largas escritas por la IA, no palabras del propietario.
- Ninguna intervención tenía una sola aplicación registrada: no había forma de medir progreso.
- El riesgo no es que falten tablas; es que la IA escriba párrafos que nadie vuelve a poner a prueba. **El diseño debe hacer difícil escribir una hipótesis sin evidencia y fácil registrar una aplicación o una contradicción.**

## Principios

1. **Reutilizar Foundation e Identity.** Lo que cuenta el propietario entra como `foundation.event` (su relato, intacto); la IA escribe una `interpretation` aparte, append-only. Las personas se enlazan al grafo de Identity, nunca dentro de un tipo o etiqueta.
2. **Sin barreras entre dominios ni agentes** ([SINGLE_OWNER_DOMAIN_SCOPE](SINGLE_OWNER_DOMAIN_SCOPE.md)). Valen dos reglas en su lugar:
   - **Pertinencia (carga):** Therapy se carga solo cuando la conversación lo hace pertinente (Progressive Retrieval). Una conversación de Work no trae contexto de Therapy por sí sola.
   - **Límite de salida:** ningún dato de Therapy aparece en facturas, mensajes, documentos o cualquier salida que verá otra persona, ni se vuelve hecho de otro dominio.
3. **Hechos, afirmaciones e hipótesis separados.** Una hipótesis nunca es un hecho (igual que en Work).
4. **Lo más simple que cumple.** Pocas piezas, cada una con un uso comprobado. Beta 3 tenía siete tipos de objeto y solo usó uno.

## Piezas

### 1. Episodio — la unidad de evidencia

Un acontecimiento es **un** episodio aunque se cuente tres veces. Varios eventos de Foundation pueden apuntar al mismo episodio. La evidencia se cuenta por episodio independiente, no por relato ni por enlace.

Marco del episodio (campos opcionales, se llenan con lo que el propietario dijo): contexto, primer cambio que notó, impulso, interpretación, decisión, conducta, efecto inmediato, efecto posterior. Referencias a Health o Personal por id, sin copiar sus datos.

### 2. Afirmación — clases cerradas

Cada afirmación de un episodio tiene una de estas clases: **hecho reportado**, **estado o emoción**, **conducta**, **interpretación del propietario**, **decisión o regla**, **marcador de progreso**. El tema va aparte, como etiquetas libres. Las afirmaciones se escriben en palabras del propietario o muy cerca de ellas, no como síntesis.

### 3. Hipótesis — con evidencia a favor y en contra

- **No se guarda sin al menos un episodio que la respalde.**
- Cada vínculo es **a favor** o **en contra**; una hipótesis se puede contradecir y su respaldo puede bajar.
- **El respaldo se calcula** a partir de episodios independientes a favor y en contra. Ningún LLM asigna confianza.
- Estados: `ACTIVE`, `DORMANT`, `FAVORED`, `DISCARDED`, `SUPERSEDED` (con puntero a la que la reemplaza).
- **Límite: 8 hipótesis activas.** Una nueva entra solo si otra pasa a `DORMANT`. Una dormida vuelve a activa con un episodio nuevo.
- Una hipótesis de tipo causal («X dispara Y») se marca como tal.

### 4. Patrones y disparadores — vistas, no tablas

- **Patrón:** una hipótesis que cumple un umbral de episodios independientes a favor y ninguno reciente en contra. Se calcula; nadie lo escribe a mano. Nunca a partir de un solo episodio.
- **Disparador:** una hipótesis causal que cumple el mismo umbral.

### 5. Intervención y aplicación — desde el día uno

- **Intervención:** una herramienta del propietario (nombre, en qué consiste, para qué sirve). Las definiciones iniciales se copian de las de Beta 3 **en la implementación, de base a base**, como punto de partida (decisión del propietario); no son datos interpretados y no entran en Git.
- **Aplicación:** cada vez que la usa: cuándo, en qué contexto (episodio si existe), resultado reportado y **momento de conciencia**: `DESPUES`, `DURANTE` o `ANTES`. Pasar de «después» a «antes» es la métrica de progreso.

## Reglas de comportamiento (dominio Therapy)

Viven en `foundation.owner_rule` con `scope='therapy'` y se cargan solo con `foundation.index('therapy')`, igual que las reglas de Work. Incluyen el **modo terapeuta** que el propietario usaba con GPT (DECISIONS P4) y estas reglas:

- **Crisis primero:** si hay angustia aguda, primero se atiende a la persona; registrar viene después y solo si procede.
- **Cuándo no escribir:** una emoción incidental en otra conversación no autoriza registro, hipótesis ni patrón.
- **Correcciones del propietario** actualizan el modelo antes de analizarse.
- **Buscar contraejemplos** activamente; no inferir mecanismo por co-ocurrencia.

El texto exacto de cada regla lo aprueba el propietario antes de guardarse.

## Fuera de v1

- **Migración de datos de Beta 3** (observaciones, hipótesis, eventos): no hasta que el dominio esté estable (decisión del propietario). Cuando llegue: corpus de prueba que se reinterpreta con este contrato; las hipótesis entran como candidatas sin verificar y tienen que volver a enlazar su evidencia.
- **Observador longitudinal autónomo:** no. Si llega, empieza proponiendo cambios en una cola que el propietario aprueba; nunca escribe directamente.
- Metas: se deciden después de ver T1–T3 con datos.

## Continuidad y consumo

[Plan de continuidad](THERAPY_CONTINUIDAD.md) · T0-02. Mantenimiento de T1 antes de T2, responsabilidades por dominio, frutos y prueba integral. El plan distingue la dirección aprobada de los mecanismos pendientes de validar.

## Gates de implementación (en orden)

| Gate | Qué | Criterio de cierre |
|---|---|---|
| T1 | Dominio `therapy` en Foundation, episodio y afirmaciones; reglas del dominio | Un relato contado dos veces queda como un episodio; afirmaciones con clase cerrada; RLS activo; sin datos de Therapy en salidas Office |
| T2 | Intervención + aplicación; definiciones iniciales copiadas de Beta 3 | Aplicación con momento de conciencia; lista de aplicaciones por intervención |
| T3 | Hipótesis con evidencia a favor/en contra, respaldo calculado, límite de 8, dormidas, supersede con puntero | Sin episodio no se crea; el respaldo baja con una contradicción; la 9.ª activa se rechaza |
| T4 | Vistas de patrón y disparador | Un solo episodio nunca produce patrón |
| T5 | Recuperación contextual en una conversación nueva | Otro agente retoma hipótesis activas, intervenciones y aplicaciones recientes sin cargar todo |

Cada gate: migración nueva con prueba sintética en `tests/t*`, cadena limpia en CI, aplicación en alojado con autorización del propietario.
