# ROADMAP — Ariel OS Beta 4

**30 de diciembre de 2026 · Therapy.** [Plan de continuidad](THERAPY_CONTINUIDAD.md) aprobado como dirección. T1 sigue cerrado. Aplicar [VAL-01](FUNCTIONAL_REQUIREMENTS.md#val-01) en todos los dominios. Para T1 rastrear primero casos reales en lectura, elegir regresiones de TC01–TC05 según hallazgos y verificar el fruto en uso tras la entrega. Luego T2, T3, T4, T5, diseño de la extensión EDL1 y salidas por destinatario. Sin cambios de despliegue.

**Corte del 26 de diciembre de 2026, CST.** Git y Supabase hasta 077. Ver [HANDOFF](HANDOFF.md) para despliegue, vigencia y pruebas. Las secciones posteriores al corte histórico conservan sus fechas originales.

## Seguimiento vigente

- Profile. #124 y #127 cerrados por #126 y #128 en su alcance de implementación y laboratorio. En #129 verificar admisión, autorización y recuperación en fuentes reales. En #150 trazar una oportunidad desde el recibo hasta su uso o descarte en otro turno, sin confundir aviso con aprendizaje. A vence el 2 de enero a las 20:31 CST. B requiere verificación independiente.
- Work. #144 sigue abierto tras G0. Evaluar fidelidad con el banco de #145 y separar medición de cambios operativos. La integración de 075 y 076 por #149 permitió cerrar #143 y #146.
- Respaldo. [Restauración 073](evidence/2026-12-17-b1-hosted-restore.md) y restauración 076 correctas. En #138 falta acreditar las pruebas negativas específicas que se detallan en HANDOFF.
- Coordinación. #139 contiene la respuesta del piloto. #140 es el canal experimental que debe permanecer fuera de main. #141 propone un flujo de revisión distinto, pendiente de decisión.
- Android. El trabajo previo de #123 continúa en [SupaBridge #151](https://github.com/Seyllc/ariel-os-beta4/pull/151). Antes de implementar, revisar identidad del dispositivo, firma, permisos y prueba de ingesta. PORT-01 sigue en #107 como propuesta de instancias independientes. Conciliar su diseño de Profile con 065–070.

## Compras de materiales

Prioridad alta registrada en #123 el 10 de diciembre. Falta aprobar el diseño. Conservar una lista general y permitir asociar material a un trabajo. Capturar faltantes mencionados al conversar, recuperar la lista al anunciar una visita a la tienda, agrupar por pasillo o tipo y dar una versión breve para escuchar. Respetar los límites entre dominios.

## Corte histórico del 28 de noviembre

**Estado (2026-11-28):** 43 migraciones en `main` y en alojado, esquema vivo idéntico ([auditoría](evidence/2026-11-28-sync-audit.md)). Datos reales bajo el piloto W6 en work, identity, office, finance y therapy. Work funcional, Office v1 cerrado, Finance en uso, Therapy T1 cerrado. W9 (calendario sigue a las visitas DONE), FN2 (cheques sin número) y W10 (visitas tentativas como eventos de todo el día) el 2026-11-28. Siguiente: T2.

## Bloque 1 — una sola verdad, instalación canónica desde cero

| Criterio | Resultado |
|---|---|
| `sql/001–011` sin huecos, 3A y experimentos fuera de ejecución | **PASS** en main ([PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32)) |
| Nueva base PG17 + suite F0–F5 + prueba ficticia de tres ubicaciones | **PASS** ([CI #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840)) |
| Resguardo del esquema alojado experimental antes del reset | **PASS** ([archivo y PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md)) |
| Reset de Supabase Beta 4 y aplicación **exacta** de los 11 SQL | **PASS**; cero `pilot_*`, cero bucket/intake antiguo; 11/11 bytes idénticos |
| Misma aceptación de tres ubicaciones ficticias en alojado | **PASS**, 8 eventos sintéticos, Work/correcciones/pendientes verificados; [evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md) |

**Bloque 1 CERRADO**. El proyecto Beta 4 alojado y los archivos de `main` expresan un solo esquema reconstruible. Nada de Beta 3 fue alterado.

## Bloque 2 — canal conversacional real con contenido todavía ficticio

**Cerrado (2026-11-21).** Criterio aprobado por el propietario el 2026-11-20 ([B2-01](DECISIONS.md)): una conversación de ChatGPT llega a Foundation y otro agente la interpreta y aplica Work.

| Criterio | Resultado |
|---|---|
| 1. Interpretación desde otro agente sin editar el evento | **PASS** alojado ([evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md)) |
| 2. Claim y pendiente en la ubicación correcta | **PASS** alojado, tras la confirmación del propietario |
| 3. Replay `DUPLICATE` sin efectos nuevos | **PASS** alojado |
| 4. Lectura desde otra conversación | **PASS**: ChatGPT sin contexto, vía probe → bootstrap ([evidencia](evidence/2026-11-21-b2-criterion4-context-free-agent.md)) |
| Defecto: la ambigüedad no era visible fuera del JSON | **Corregido**: `012_confirmation_inbox` (preguntas `AGENT` y `SERVER`) PASS en CI PG17 y en alojado; paridad 12/12 ([evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md)) |

## Work v1 — propuesto

Diseño en [WORK_V1](WORK_V1.md): gates W1 (continuidad + multi-hecho) → W2 (personas/compañías/propuestas) → W3 (trabajos) → W4 (visitas + calendario) → W5 (horas) → W6 (datos reales). Diseño **aprobado y fusionado** (PR #36). **W1 cerrado**: 013 + 014 en `main`, CI PG17 PASS, aplicados en alojado con paridad 14/14 ([evidencia](evidence/2026-11-21-hosted-w1.md)). **W2 cerrado**: 015 en `main`, CI PG17 PASS, aplicada en alojado con paridad 15/15 ([evidencia](evidence/2026-11-21-hosted-w2.md)). **W3a cerrado** (trabajos): 016 en `main`, CI PG17 PASS, aplicada en alojado con paridad 16/16 ([evidencia](evidence/2026-11-21-hosted-w3a.md)). **W3b cerrado** (tipos de hecho, hipótesis, decisiones): 017 en `main`, CI PG17 PASS, aplicada en alojado con paridad 17/17 ([evidencia](evidence/2026-11-21-hosted-w3b.md)). **W3 completo.** **W4 cerrado** (visitas y calendario): 018 en `main`, CI PG17 PASS, aplicada en alojado con paridad 18/18 ([evidencia](evidence/2026-11-21-hosted-w4.md)). **W5 cerrado** (horas): 019 en `main`, CI PG17 PASS, aplicada en alojado con paridad 19/19 ([evidencia](evidence/2026-11-21-hosted-w5.md)). **Work v1 completo con datos sintéticos.** **Gate PR cerrado** (Progressive Retrieval R0–R4 para todos los dominios): 020 en `main`, CI PG17 PASS, aplicada en alojado con paridad 20/20 ([evidencia](evidence/2026-11-21-hosted-pr.md)). **Gate PR2 cerrado** (R3 adaptativo): 021 en `main` y en alojado con paridad 21/21 ([evidencia](evidence/2026-11-21-hosted-pr2.md)). **W6 autorizado (2026-11-21):** **W6a cerrado:** la puerta controlada (023) está en `main` y en alojado con paridad 23/23, y el **piloto real W6 está abierto** ([evidencia](evidence/2026-11-21-hosted-w6a.md)). **Gate PR3 cerrado** (R1 por dominio, efectos, procedencia, consultado / no consultado): 022 en `main` y en alojado con paridad 22/22 ([evidencia](evidence/2026-11-21-hosted-pr3.md)). Motor transversal de descubrimiento: esperará un segundo dominio real. *(Texto de 2026-11-21: W6 se autorizó y se abrió después; véase «Work — funcional con datos reales».)*

## Office v1 — cerrado (2026-11-26)

Gates O1, O3, O5–O9 y O2 en alojado. Facturación real desde Beta 4 (PDF + correo desde Gmail, archivo en Drive), precios del propietario con historia, pagos en Finance. Papeles personales validados con casos hipotéticos hasta el primer caso real. Criterios en [DECISIONS O2-01](DECISIONS.md).

## Work — funcional con datos reales, estabilidad pendiente

Tres ciclos reales completos, de ticket a pagado (W6). Criterios de estabilidad propuestos en W7-01, no adoptados todavía.

## Therapy — en curso

Diseño aprobado: [THERAPY_V1](THERAPY_V1.md) (DECISIONS T0-01). Sin migración de datos de Beta 3 hasta que el dominio esté estable.

| Gate | Estado |
|---|---|
| T1 — episodios y afirmaciones (042) + W6 cubre Therapy (043) | **Cerrado**: `main` (PR #66) y alojado; CI PG17 PASS; reglas del dominio guardadas (11) |
| T2 — intervención + aplicación | **Siguiente gate tras mantenimiento T1.** Falta que el propietario elija qué definiciones de Beta 3 se copian |
| T3 — hipótesis con evidencia, límite de 8 | Pendiente |
| T4 — vistas de patrón y disparador | Pendiente |
| T5 — recuperación contextual en conversación nueva | Pendiente |

## Health — en curso

Diseño aprobado: [HEALTH_PERSONAL_V1](HEALTH_PERSONAL_V1.md) (DECISIONS H0-01). Orden: H1 → P1 → ronda T2, H2, P2.

| Gate | Estado |
|---|---|
| H1 — consumo, antojos y dolor (047) + W6 cubre Health (048) | **Cerrado**: `main` (PR #73) y alojado; CI PG17 PASS; reglas del dominio guardadas (5) |
| H2 — sueño y medicamento (053) | **Cerrado**: `main` (PR #84) y alojado; CI PG17 PASS |
| H3 — enlace Health ↔ Therapy | Pendiente |
| P1 — metas, gustos y acontecimientos de vida (049) + W6 cubre Personal (050) | **Cerrado**: `main` (PR #76) y alojado; CI PG17 PASS; reglas del dominio guardadas (4) |
| P2 — rutinas, proyectos propios, ayudas a otros | Pendiente |

## X1 — casos mixtos entre dominios — **cerrado** (PR #79, alojado; R1 2,960)

Aprobado por el propietario el 2026-12-01 08:42 CST (🟢). Prueba ficticia, como la de tres ubicaciones, con un mensaje que toca varios dominios (por ejemplo: una visita de trabajo, dolor de espalda al cargar equipo y un consumo en la tarde). Criterio:

1. La visita y las horas quedan en Work.
2. El dolor y el consumo quedan en Health, enlazados entre sí.
3. Nada de Health, Therapy ni Personal aparece en facturas ni en mensajes para el cliente.
4. Solo se abren los dominios que el mensaje toca (Progressive Retrieval).

Incluye afilar las líneas «ábreme cuando…» de cada dominio para que el índice R1 vuelva a quedar bajo 3,000 caracteres.

## Recuperación general y precisión contextual — prioridad alta después de Profile (2026-12-10 CST)

[DECIDED — OWNER] Terminar Profile y dejarlo andando primero, luego atender con prioridad alta los problemas transversales descubiertos en el uso conversacional por Claude. No convertir Profile en un parche para fallos de otros dominios ni desplazar el tramo PRF actual. Orden entre estos pendientes y otros de prioridad alta por decidir después del cierre de Profile. Los síntomas son reportes de uso del agente; causa técnica y reproducción aún NO VERIFICADAS.

- **Identity — identificación y relaciones:** auditar resolución de personas y contexto mínimo canónico (identidad/rol/relación con procedencia y límites); no inferir parentesco ni confundir persona identificada con datos procesados. Probar nombres ambiguos, relaciones desconocidas y consulta contextual al resolver identidad.
- **Foundation / Progressive Retrieval — descubrimiento y enrutamiento:** revisar disparadores del índice y recuperación a partir de entidades resueltas, dominios y referencias temporales. Exponer contexto mínimo pertinente, indicar qué más se puede consultar sin volcar toda la base, conservar alcance Work/Office/Finance según solicitud y distinguir entradas mixtas. Identificar si el fallo es contrato, dato inexistente o el agente no consultó; no añadir duplicación de hechos en Profile.
- **Dominios canónicos / procedencia temporal:** revisar recuperación de fechas e hitos y diferenciar tiempo del hecho, registro, precisión, ausencia y fecha inferida. Probar que una fecha desconocida no se sustituye por la fecha de conversación o captura; cronología recuperada desde el productor (Personal, Therapy, Work, etc., según el hecho) antes de afirmar antigüedad o secuencia.
- **Foundation / EDL1 — correcciones operativas y aprendizaje:** revisar descubrimiento de reglas, aclaraciones de semántica del sistema y errores recurrentes de agentes; comprobar que correcciones ya registradas sean recuperables en el ámbito pertinente y que no se conviertan automáticamente en reglas autorizadas. Las correcciones de comprensión del propietario permanecen en Profile, las de identidad/hecho en su productor.

Diseñar y reproducir por separado tras Profile, con pruebas multiagente y casos adversariales sintéticos; no hay todavía cambio de código ni diagnóstico de causa definitivo. Ver [PROFILE_RETRIEVAL_CONSUMPTION](PROFILE_RETRIEVAL_CONSUMPTION.md) para los aspectos que sí corresponden a Profile.

## Datos reales

**Abiertos bajo el piloto W6** (autorizaciones del propietario por dominio: work e identity 2026-11-21, office 2026-11-21, finance 2026-11-24, therapy 2026-11-27). Cerrar W6 es el interruptor de apagado y detiene toda captura real. Direcciones reales, fotos, mensajes de terceros y datos de los dominios sensibles nunca entran en Git.

[HANDOFF actual](HANDOFF.md) · [DECISIONS](DECISIONS.md) · [HISTORY](HISTORY.md)

## Migración de datos de Beta 3 — pendiente, prioridad sin decidir (registrado 2026-12-12)

Pedido por el propietario: que quede como pendiente explícito; la prioridad la decide él más adelante. Hoy Beta 4 trabaja con lo capturado desde el piloto W6; la historia de Beta 3 (`tfxgsndeaebctdatueox`) sigue allá, intacta.

Lo ya acordado, sin rediseñar:

- Beta 3 es solo lectura durante todo Beta 4 (AGENTS.md); ninguna sincronización hacia Beta 3.
- Se exportan los datos y estructuras que funcionaron, no los parches (decisión del propietario para v4).
- Orden (2026-11-17): primero un pipeline completo de punta a punta en Beta 4; después pasar por él los casos `needs_interpretation` de Beta 3, uno de punta a punta y luego más; migrar de verdad solo cuando procese todos.
- Por dominio: Therapy no migra hasta que el dominio esté estable y el propietario elige qué intervenciones copiar (T2); Profile no se llena desde memorias o conversaciones históricas sin consentimiento y política de importación (PRF-05).
- Pendiente de diseño: inventario de qué hay en Beta 3 por dominio, mapeo a Beta 4, procedencia de lo importado (marca de origen, sin mezclarse con lo capturado en vivo), ensayo sobre copia restaurada con B1 antes y después, y criterio de cierre.


## X2 — índice de arranque v2 — **cerrado** (PR #82, alojado; R1 2,000)

Diseño: [X2_ENTRY_INDEX_V2](X2_ENTRY_INDEX_V2.md).

## Ideas futuras (sin plan ni fecha)

Ideas que el propietario considera valiosas pero que **no están planeadas a corto plazo**: primero se termina la base del sistema. No se diseñan ni se implementan sin una instrucción nueva del propietario.

### Observador en segundo plano (registrado 2026-12-01)

Un proceso que estudia en segundo plano las interacciones con los agentes y lo que entra a la base, para detectar patrones en cómo se comunica el propietario (por ejemplo, con ciertas personas) y afinar su perfil con el tiempo. Viene de Beta 3, donde quedaron dos preferencias: un solo decisor semántico autónomo dentro de los contratos de cada dominio, pensado como cola asíncrona con un worker externo, y fragmentos textuales mínimos solo como evidencia, con fuente y fecha y solo en Personal y Therapy.

Puntos que deberá resolver su diseño, propuestos por el agente el 2026-12-01 y aceptados por el propietario como base para cuando llegue el momento:

1. **Terceros:** estudia la conducta del propietario, no la de las demás personas; de ellas solo guarda lo indispensable para entender el contexto.
2. **Nunca autoridad:** no escribe hechos ni patrones; solo propone hipótesis con evidencia a favor y en contra a una bandeja que revisa el propietario (o su terapeuta). Se vuelven patrón solo con su confirmación (reglas de Therapy: sin lectura de mentes, patrones sin inventar, cuidar el sesgo de confirmación).
3. **Dónde corre y cuánto cuesta:** Supabase guarda y valida pero no razona; el análisis necesita un modelo en una tarea programada o un worker, con costo por corrida. Decidir frecuencia y alcance de lectura.

Prerrequisitos: X1 y la ronda T2, H2, P2 cerradas (Therapy, Personal y Health conectados y probados).
