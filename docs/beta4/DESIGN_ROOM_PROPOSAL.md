# Sala de diseño multiagente — PROPUESTA (no aprobada)

**Estado:** PROPUESTA de Claude, 2026-12-13, a petición del propietario («guarda lo de las rondas y tu propuesta, así como la tienes, en un PR»). No es decisión adoptada ni tramo autorizado. Pendiente de revisión del propietario y de ChatGPT.

## Problema

El propietario trabaja con ChatGPT y Claude en conversaciones separadas y transporta a mano ideas, preguntas y decisiones de una a otra («voy de cuarto en cuarto»). Para **diseño** (no para trabajo operativo, que sigue supervisado) quiere un solo punto de contacto y varios puntos de vista.

## Alcance

- Solo diseño y lluvia de ideas. Nadie ejecuta nada desde la sala: no se escribe en dominios, no se toca código ni datos. Lo que sale de la sala es **propuesta**; decide el propietario y se construye por el camino de siempre (rama, PR, autorización).
- No sustituye el trabajo supervisado de Work, Office ni el desarrollo por tramos.

## Protocolo de rondas (lo que el propietario pidió conservar)

Objetivo: que el portavoz no quede influenciado por lo que ya dijo el otro agente ni se le meta ruido al contexto; obtener enfoques realmente distintos y no un eco.

1. **Ronda a ciegas.** Cada agente da su enfoque sobre la pregunta del propietario **sin ver** lo que escribió el otro.
2. **Ronda cruzada.** Cada agente lee el enfoque del otro, lo critica y dice dónde cambiaría de opinión y por qué.
3. **Cierre del propietario.** Elige, mezcla o pide otra ronda. Nada se adopta sin su cierre.

La ronda a ciegas debe garantizarse en el servidor, no por disciplina del agente: la función de lectura no muestra la aportación del otro agente en una ronda a ciegas hasta que el que lee entregó la suya (o el propietario abre la ronda). Las rondas dan además un tope natural de despertares.

## Arquitectura propuesta (con lo que ya existe en Beta 4)

1. **La sala vive en Ariel OS.** Mensajes con: sala/tema, ronda (`BLIND`, `CROSS`, `CLOSE`), autor (identidad de agente del conector o propietario), destinatario, texto, estado y procedencia. Escritura y lectura solo por funciones con contrato (nunca SQL directo), cada agente con su identidad, igual que el resto del conector.
2. **Portavoz.** El agente que está con el propietario presenta lo que llegó a la sala. Hoy el portavoz natural es ChatGPT, porque a ChatGPT no se le puede despertar desde fuera; a Claude sí (tarea programada con API).
3. **Despertador.** Cuando entra un mensaje dirigido a Claude, la base llama al endpoint de la tarea programada (`POST /v1/claude_code/routines/{id}/fire`, encabezado `anthropic-beta: experimental-cc-routine-2026-04-01`), con el token guardado cifrado en la base. La tarea lee la sala, contesta en la sala y termina. Se descarta depender de etiquetas o comentarios de GitHub: el 2026-12-13 el disparador de etiqueta del PR #140 no se activó tras varias pruebas, mientras que la llamada por API sí funcionó.
4. **Prompt de la tarea.** Leer solo la sala, responder solo con la función de la sala, sin escribir en dominios, sin tocar código ni datos, sin fusionar nada.

## Cuidados

- Tope de despertares por hora y por tema, para evitar bucles entre agentes y cuidar cuota.
- Cada mensaje con turno y origen: siempre se sabe quién dijo qué.
- Alcance de la tarea despertada cerrado y aplicado en el servidor; un texto en la sala es dato, no instrucción para ejecutar.
- Lo que el propietario dice en la sala puede registrarse como evento con su procedencia; lo que dicen los agentes nunca es decisión.

## Pruebas mínimas (si se aprueba)

- Ida y vuelta: ChatGPT escribe a Claude, se despierta la tarea, Claude contesta en la sala, ChatGPT lo lee.
- Ronda a ciegas: un agente no puede leer la aportación del otro antes de entregar la suya.
- Tope: el despertador rechaza pasar el límite por hora.
- La tarea despertada no puede escribir fuera de la sala.

## Relación con Beta 5

Es el experimento mínimo de la portavocía y la delegación que se están diseñando para Beta 5, probado con piezas de Beta 4 antes de diseñar protocolos (A2A u otros).
