# Health y Personal v1 — diseño conjunto con Therapy (sin migraciones)

**Estado:** PROPUESTO para revisión del propietario (2026-11-30). Respuestas del propietario a P-1…P-5 incorporadas el mismo día (ver «Respuestas»). Ningún dato real de Health, Personal ni Therapy va en Git: este documento describe estructura y reglas, no contenido. Las preguntas abiertas están al final y bloquean la implementación hasta que el propietario las conteste.

## Por qué juntos

El propietario pidió diseñar Health y Personal uno tras otro, junto con Therapy, porque comparten muchos acontecimientos. Un mismo momento (por ejemplo, un consumo después de un pleito) tiene un hecho de salud, un significado terapéutico y un contexto de vida. Si cada dominio se diseña por separado, aparecen huecos y duplicados en las orillas.

Lo que se hace junto son **las fronteras**. Cada dominio se construye después con sus propios gates, pruebas y autorización, como Work, Office y Therapy. La continuidad entre agentes la da el repo y la base, no que trabaje la misma instancia.

## Fronteras: quién es dueño de qué

| Dominio | Es dueño de | No guarda |
|---|---|---|
| **Health** | Hechos del cuerpo y del tratamiento: consumo (sustancia, cantidad en la unidad del propietario, hora, vía), sueño, medicamento y sus ajustes, síntomas, condiciones que el propietario nombra, citas con sus profesionales de salud. | Por qué pasó ni qué significa. Eso es Therapy. |
| **Therapy** | Lo que el propietario siente, interpreta y decide sobre su vida interior; hipótesis, intervenciones y aplicaciones ([THERAPY_V1](THERAPY_V1.md)). | Cantidades, horarios ni dosis. Los referencia por id. |
| **Personal** | La vida del propietario fuera del trabajo: metas, gustos y preferencias, historia de vida (acontecimientos que marcan), proyectos personales (vehículos, aficiones), rutinas. | Personas: viven en Identity. Sentimientos e interpretaciones: viven en Therapy. |
| **Identity** (existe) | Personas y relaciones (familia, amistades, ex parejas, profesionales de salud), lugares y objetos. | — |

**Regla de enlace:** un acontecimiento que toca varios dominios entra **una vez** como `foundation.event`, con el relato del propietario intacto. Cada dominio escribe solo su parte y apunta a las otras por id. Nada se copia entre dominios.

Ejemplo (ficticio): «Me fumé dos jalones porque me dolía la ciática y me peleé con alguien.»
- Health: consumo, 2 jalones, hora aproximada, contexto `dolor`.
- Therapy: episodio con el impulso, la interpretación y la conducta, enlazado al consumo de Health.
- Identity: la persona con la que fue el pleito, si se nombra.

## Lo que enseñó Beta 3

- **El conteo no se sostuvo.** En Beta 3 hay 8 episodios de consumo desde agosto, aunque el propietario reporta un uso frecuente. La cantidad («2–3 jalones») vivía dentro de un JSON y no se podía sumar. Si registrar cuesta trabajo o se siente como confesión, no se registra.
- **Los tipos se dispararon.** Health tiene 27 observaciones con 24 tipos distintos y Personal tiene 46 eventos con unos 40 tipos: casi uno por fila. Misma lección que Therapy: clases cerradas y temas como etiquetas libres.
- **Personal mezcló cosas sin relación:** reparaciones de vehículos, inventario de un videojuego, historia de pareja y trámites legales, todo en `events`.

## Principios

1. **Registrar un consumo debe costar una frase.** «Dos jalones, dolor» se convierte en un registro con cantidad sumable. Sin preguntas obligatorias: lo que no se dijo queda vacío, no se inventa.
2. **Sin vergüenza ni sermón** (regla Therapy `record_is_not_analysis`). El registro es neutral. Un aviso de seguridad solo con riesgo real o nuevo, una vez por asunto (regla global ya vigente).
3. **Hechos, no interpretaciones,** en Health y Personal. La interpretación va a Therapy.
4. **Clases cerradas, temas libres** en los tres dominios.
5. **Límite de salida** (FR-ROUTE-06 revisado): nada de Health, Personal o Therapy sale en facturas, mensajes o documentos para terceros. **Excepción propuesta, pendiente del propietario (P-1):** resúmenes que el propietario pide expresamente para su terapeuta o su psiquiatra.
6. **Carga por pertinencia:** cada dominio se abre solo cuando la conversación lo toca.

## Piezas propuestas

### Health

- **Consumo:** sustancia, cantidad (número + unidad del propietario, por ejemplo «jalones»), hora (exacta o aproximada, con su precisión), vía, contexto en etiquetas (`dolor`, `transicion`, `soledad-noche`, `trabajo`…), antojo antes y después (0–10, opcional). Vistas: total por día, por semana, días sin consumo, comparación contra la semana anterior.
- **Antojo resistido:** un antojo que no terminó en consumo también se registra (hora, intensidad, qué hizo). Es la mitad del progreso y Beta 3 casi no lo tiene.
- **Sueño:** inicio, fin o duración, calidad o puntuación si la hay.
- **Medicamento:** nombre, dosis, horario y cambios con fecha y quién lo indicó (ajustes de la psiquiatra). Tomas opcionales.
- **Dolor:** zona, intensidad 0–10 opcional, hora; enlazable a un consumo o a un episodio de Therapy.
- **Síntoma / condición:** solo lo que el propietario nombra; nunca un diagnóstico inferido.
- **Cita de salud:** con quién (Identity) y cuándo. El contenido de la sesión, si se cuenta, va a Therapy.

### Personal

- **Meta:** título, por qué importa, estado. Puede referenciar episodios de Therapy o hechos de Health.
- **Preferencia / gusto:** clave + valor, con procedencia y vigencia.
- **Acontecimiento de vida:** lo que marca la historia (pérdidas, mudanzas, cambios grandes), con fecha aproximada y personas de Identity. El significado va a Therapy.
- **Proyecto personal:** vehículo, afición o cosa propia con bitácora (por ejemplo, la F-250). Pendiente de decidir si vive aquí o en un dominio Projects (P-4).
- **Rutina:** solo si el propietario la declara.

## Gates propuestos (en orden)

| Gate | Qué | Criterio de cierre |
|---|---|---|
| H1 | Dominio `health`, consumo y antojo resistido, vistas de conteo | Una frase produce un registro sumable; el total diario cuadra; RLS; nada de Health en salidas Office |
| H2 | Sueño y medicamento con cambios | Un ajuste de dosis queda con fecha y quién lo indicó, sin borrar la dosis anterior |
| H3 | Enlace Health ↔ Therapy | Un episodio de Therapy apunta a un consumo; el consumo no copia el relato |
| P1 | Dominio `personal`: metas, preferencias, acontecimientos de vida | Clases cerradas; personas solo por Identity |
| P2 | Proyectos personales (o se mueven a Projects, según P-4) | Una bitácora de vehículo con entradas fechadas |

Cada gate: migración nueva con prueba sintética, cadena limpia en CI, aplicación en alojado con autorización del propietario. La migración de datos de Beta 3 queda fuera de v1, como en Therapy.

## Respuestas del propietario (2026-11-30, 21:03 CST)

- **P-1 → resumen para sus profesionales, canónico y pedido por él.** En Beta 3 los resúmenes semanales los pedía camino a terapia o porque su terapeuta preguntó algo concreto, y esa pregunta enfocaba el resumen. Así mantenía el límite: la información no pasa a otros dominios, pero puede sacar un condensado. **Propuesta:** función de lectura `therapy.session_brief(desde, hasta, enfoque)` que solo se llama cuando el propietario lo pide, devuelve el resumen **al propietario** (él decide qué lleva) y no escribe nada en otros dominios. El límite de salida sigue igual: Ariel OS no envía nada a terceros.
- **P-2 → unidad: «fumadas» (también «baisas»).** Vía única: fumada; no se pregunta. El antojo 0–10 queda opcional (sin respuesta todavía).
- **P-3 → el sueño importa,** pero ya lo mide su smartwatch (etapas, REM, despertares); falta el puente automático a la base. Health Connect está disponible en su teléfono (`SleepSessionRecord`), pero la consulta del 2026-11-28 al 2026-11-30 regresó **0 sesiones**: el reloj quizá no sincroniza con Health Connect. NO VERIFICADO cuál app usa el reloj. Medicamento y dolor: sin respuesta todavía.
- **P-4 → Proyectos solo lo que es suyo y él decide** (Ariel OS, Genshin, un vehículo propio cuando lo tenga). Las ayudas a proyectos de otras personas (amigos, vehículos ajenos) no son proyectos suyos: **propuesta**, registrarlas en Personal como actividad enlazada a la persona en Identity, o en Work si se cobran.
- **P-5 → Health primero** por urgencia; Personal también es importante y va después.

### Respuestas del 2026-12-01 (08:00 CST)

- **Medicamento y dolor:** sí debe haber apartado de medicamento y registro de dolor desde el diseño. Hoy no hay un cambio que registrar; cuando la psiquiatra ajuste algo, el propietario lo registra. **Dolor** se agrega como pieza de Health (zona, intensidad 0–10 opcional, hora), enlazable a un consumo como contexto.
- **Reloj:** Huawei Watch GT 5 (según el propietario) con la app Huawei Health. Huawei Health no escribe en Health Connect; hace falta una app puente de terceros (NO VERIFICADO cuál). Si los datos llegan a Health Connect, un agente en la app del teléfono puede leerlos durante una conversación; una tarea programada en la nube no tiene acceso al teléfono, así que la automatización completa sin conversación queda NO RESUELTA. Alternativa inmediata: exportación manual. El propietario quiere automatizarlo.

### Respuestas del 2026-12-01 (08:22 CST)

- **Datos reales de Health:** autorizados por el propietario («Te autorizo a uso de datos reales»). Se materializa en H1 extendiendo W6 a `health`, como 043 hizo con Therapy.
- **Sustancias:** por ahora solo se crea metanfetamina, pero el catálogo debe permitir agregar desde el inicio otras sustancias, medicamentos, cafeína u otras cosas sin migración nueva.
- **Antojo 0–10 antes y después:** sí, opcional; el propietario lo usó mucho al empezar y le sirve como escala.
- **Orden (lectura del agente, confirmar):** H1 → P1 → ronda de T2, H2 y P2. Therapy T2 en pausa hasta entonces.

## Preguntas abiertas (originales)

- **P-1 Resúmenes para tus profesionales:** ¿se permite que, cuando tú lo pidas, se armen resúmenes de Health/Therapy para tu terapeuta o tu psiquiatra? (Hoy el límite de salida lo prohíbe.)
- **P-2 Unidad del consumo:** ¿cuentas en jalones, en sesiones, en cantidad comprada, o en varias? ¿Te sirve el antojo de 0 a 10 antes y después?
- **P-3 Qué más de salud te importa contar desde el inicio:** sueño, medicamento, dolor (la ciática aparece como disparador), comida, otra cosa.
- **P-4 Vehículos y aficiones:** ¿Personal o un dominio Projects aparte?
- **P-5 Orden:** propuesta H1 → H2 → H3 → P1 → P2, y T2–T5 de Therapy intercalados donde convenga. ¿O Personal antes?


## Continuidad con Therapy · T0-02

[Plan de continuidad](THERAPY_CONTINUIDAD.md). Mantener preferencias y objetivos explícitos en P1. Las rutinas y proyectos siguen en P2. Usar referencias autorizadas para consultar contexto de Health y Personal. Conservar cada dato en el dominio productor y verificar pendientes por destino en casos mixtos.
