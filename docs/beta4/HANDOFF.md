# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-21 (America/Chicago) por Claude Opus 5.5.** Gates PR, PR2, PR3, **W6a**, **O1**, **W6b**, **O3**, **O4**, **O5** y **P4** fusionados (PR #44–#55) y aplicados en alojado `lgobfwjdtdnbwcarnlil` (001–029). Las reglas del propietario para los agentes (P4-01) están cargadas: 12 globales en R1 y 4 de Work. [Evidencia P4](evidence/2026-11-22-hosted-p4.md). **W6b** (025, PR #50) aplicado: el piloto real W6 cubre work, identity y office (W6b-01). Paridad 25/25. [Evidencia](evidence/2026-11-21-hosted-w6b.md). **Piloto real W6 abierto para Work:** las capturas reales llevan `raw_payload {"pilot":"W6"}`. Work v1 completo con datos sintéticos (W1–W5); los agentes arrancan con `select public.ariel_os_probe();` → `select foundation.index();`. **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED] Repositorio cambiado a **privado** el 2026-11-20 a petición del propietario (confirmado por la API de GitHub: `private=true`).

- [VERIFIED] **Bloque 1 cerrado** (sin cambios en esta rama): `sql/001`–`011` canónicas, alojado idéntico byte a byte, aceptación de tres ubicaciones ficticias PASS en [CI PG17 #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840) y en alojado. [Evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md). Reset auditado en [archivo/PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md); incidentes anteriores en [HISTORY](HISTORY.md).
- [VERIFIED — ALOJADO] **Bloque 2, primer cruce real:** una conversación de ChatGPT capturó un evento ficticio; Claude lo interpretó desde otra sesión. Criterios 1–3 **PASS**: evento intacto, claim en Juniper Court / LAB-A / Heater West, pendiente `verify_flow` con alcance completo, replay `DUPLICATE`. [Evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md). Escrituras alojadas: solo dos interpretaciones `claude:b2:heater-filter:r1/r2` y sus efectos automáticos.
- [VERIFIED — LOCAL PG16] `sql/012_confirmation_inbox.sql` + `tests/b2/confirmation_inbox_smoke.sql`: 10/10 PASS (envelope, wait, idempotencia, supersede, respuesta, identidad, detección por servidor de alias de equipo y de unidad, sin preguntas falsas para alias único o etiqueta desconocida, inbox); regresión completa F0–F5 + 012 + tres ubicaciones PASS. Pruebas de mutación: sin el trigger de clasificación, sin el validador o sin la detección por servidor, las pruebas fallan como deben.
- [VERIFIED — CI PG17] [Run #44849925221](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44849925221): ambos jobs PASS (cadena limpia 001–012 y regresión F0–F5 + 012).
- [VERIFIED — ALOJADO] **012 aplicada** como `canonical_012_confirmation_inbox`; **paridad 12/12 byte a byte** con `sql/`. Prueba de la bandeja ejecutada en alojado con reversión por centinela: todas las aserciones PASS y cero residuos. [Evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md).

- [VERIFIED — LOCAL PG16] **W1:** `sql/013_multi_fact_items.sql` (varios hechos tipados por captura, aplicación atómica, pendientes por ítem, pregunta `SERVER` por ítem, recibos con `work_claim_count`) y `sql/014_agent_bootstrap.sql` (`public.ariel_os_probe()` → `foundation.bootstrap()`, solo lectura). `tests/w1/multifact_bootstrap_smoke.sql`: 7 bloques PASS, en cadena limpia 001–014 y en la regresión histórica completa. Mutaciones (sin validador, sin reintento por ítem, sin pregunta por ítem, aplicando solo un ítem): cada una falla como debe. La regresión encontró que el bootstrap ocultaba eventos recientes tras 20 antiguos; corregido (lo más reciente primero, con totales).
- [VERIFIED — CI PG17] [Run #44856193617](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44856193617): ambos jobs PASS con 001–014.
- [VERIFIED — ALOJADO] **013 y 014 aplicadas**; **paridad 14/14**; claims existentes con `item_key='main'`; prueba W1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w1.md).

- [VERIFIED — LOCAL PG16] **W2:** `sql/015_identity_people_relations.sql` (persona y organización; teléfono/correo normalizados como llaves fuertes; relaciones afirmadas append-only con evidencia, base y vigencia; propuestas decididas por el propietario con evento `owner_confirmation`; unidad desconocida en Work → propuesta automática; grafo `graph_edge` + `neighbors` acotado a profundidad 3; bootstrap con contrato de identidad y propuestas abiertas). `tests/w2/identity_graph_smoke.sql`: 9 bloques PASS en cadena limpia 001–015 y en la regresión histórica completa. 5 mutaciones detectadas. La prueba reveló un error propio: llamadas con efectos dentro de un mismo `OR` (el orden de evaluación no está garantizado); corregido en la prueba.
- [VERIFIED — CI PG17] [Run #44919750231](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44919750231): ambos jobs PASS con 001–015.
- [VERIFIED — ALOJADO] **015 aplicada**; paridad 15/15; prueba W2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w2.md).

- [VERIFIED — LOCAL PG16] **W3a:** `sql/016_jobs.sql` (`work.job` único por `(system, ref)`; `work.job_state` y `work.job_external_status` append-only; sobre `job` validado al enviar; el trabajo entra al paso atómico de los ítems; alcance del trabajo con preguntas y propuestas como un ítem; `job_current`, `find_job`, `job_list`, `job_timeline`; recibos `JOB_RECORDED`; bootstrap con trabajos abiertos). `tests/w3/jobs_smoke.sql`: 9 bloques PASS en cadena limpia 001–016 y en la regresión histórica. 4 mutaciones detectadas.
- [VERIFIED — CI PG17] [Run #44940481543](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44940481543): ambos jobs PASS con 001–016.
- [VERIFIED — ALOJADO] **016 aplicada**; paridad 16/16; prueba W3a en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w3a.md).

- [VERIFIED — LOCAL PG16] **W3b:** `sql/017_typed_facts_hypotheses.sql`. Contenido:
  - `kind` por ítem.
  - Hipótesis con evaluaciones append-only y evidencia del mismo sitio; nunca aparecen en `current_claims`/`history`.
  - Pendientes `VERIFY`/`DECISION`/`RESOURCE`, con la decisión elegida al cerrar.
  - Cierre de pendientes con alcance v2 o del trabajo (corrige un hueco de 013).
  - `hypothesis_list`, `pending_board`; `job_timeline` con hipótesis y decisiones; recibos `HYPOTHESIS_ASSESSED`; bootstrap con contrato `reasoning` y totales.

  `tests/w3/reasoning_smoke.sql` (trabajo ficticio de varios días): 7 bloques PASS en cadena limpia 001–017 y en la regresión histórica. 5 mutaciones detectadas. Las pruebas anteriores (W3, W2, W1, B2, tres ubicaciones, F0–F5) siguen PASS.
- [VERIFIED — CI PG17] [Run #44943720851](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44943720851): ambos jobs PASS con 001–017.
- [VERIFIED — ALOJADO] **017 aplicada**; paridad 17/17; prueba W3b en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w3b.md).

- [VERIFIED — LOCAL PG16] **W4:** `sql/018_visits_calendar.sql`. Contenido:
  - Visitas con estados append-only.
  - Admisión cerrada `DIRECT`/`DEFER`/`NEEDS_DATA`/`CONFLICT`/`USER_DECISION`; las tres últimas abren pregunta y retienen la revisión.
  - Colchón de 45 min.
  - Proyección de reservas con restricción de exclusión.
  - Cola del calendario con recibos idempotentes.
  - `visit_list`, `calendar_queue`, `record_calendar_receipt`.
  - Visitas en `job_timeline`, recibos `VISIT_RECORDED`, bootstrap con contrato `visits`, visitas activas y cola.

  `tests/w4/visits_smoke.sql`: 9 bloques PASS en cadena limpia 001–018 y en la regresión histórica. 6 mutaciones detectadas. La primera versión de la prueba no detectaba que faltara el colchón en la visita nueva; se agregó el caso inverso. Las pruebas anteriores siguen PASS.
- [VERIFIED — CI PG17] [Run #44949642163](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44949642163): ambos jobs PASS con 001–018.
- [VERIFIED — ALOJADO] **018 aplicada**; paridad 18/18; prueba W4 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w4.md).

- [VERIFIED — LOCAL PG16] **W5:** `sql/019_time_marks_hours.sql`. Contenido:
  - Marcas de llegada y salida con origen; las estimaciones se confirman con `owner_confirmation`.
  - `visit_hours`, `job_hours`, `company_hours`: tiempo en sitio, sin redondeo.
  - Marcas en `job_timeline`, recibos `TIME_MARK_RECORDED`, bootstrap con contrato `hours` y marcas pendientes.

  `tests/w5/hours_smoke.sql`: 8 bloques PASS en cadena limpia 001–019 y en la regresión histórica. 6 mutaciones detectadas. La prueba de W4 se hizo independiente de los datos de otras pruebas (su sondeo de exclusión usa su propia visita); la mutación sin exclusión sigue detectándose.
- [VERIFIED — CI PG17] [Run #44954014139](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44954014139): ambos jobs PASS con 001–019.
- [VERIFIED — ALOJADO] **019 aplicada**; paridad 19/19; prueba W5 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-w5.md).

- [VERIFIED — LOCAL PG16] **Gate PR:** `sql/020_progressive_retrieval.sql`, Progressive Retrieval R0–R4. Contenido:
  - registro `foundation.capability`;
  - `foundation.index()` (R1 acotado), `foundation.about(entidad)`, `foundation.contract(área)` (R2);
  - `event_list` (R3, sin texto crudo) y `event_source` (R4);
  - `bootstrap()` como alias del índice; el probe apunta al índice.

  `tests/pr/retrieval_smoke.sql`: 7 bloques PASS. Mide tamaños, punteros, que nada se pierde, la separación R3/R4, el volumen, 11 dominios con uno sensible y `about`. 5 mutaciones detectadas. Las pruebas W1–W5 se reescribieron para leer por niveles y, en la regresión histórica, corren después de la 020. Todo PASS en las dos cadenas.
- [VERIFIED — CI PG17] [Run #44961958550](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44961958550): ambos jobs PASS con 001–020.
- [VERIFIED — ALOJADO] **020 aplicada**; paridad 20/20; índice R1 en alojado de 2,017 caracteres (antes 13,700); prueba PR en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr.md).
- [VERIFIED — LOCAL PG16] **Gate PR2:** `sql/021_adaptive_browse.sql`. Contenido:
  - `foundation.browse(área, filtros, cursor, límite)`: filas si son pocas, grupos si son muchas, máximo dos niveles de filtro y luego páginas con cursor;
  - registro `foundation.browse_source`;
  - vistas sin texto crudo `event_brief` y `fact_brief`;
  - nueva área `work.history`.

  `tests/pr2/browse_smoke.sql`: 8 bloques PASS y 6 mutaciones detectadas. La prueba PR ahora espera 12 áreas, y el índice queda en 2,988 de 3,000 caracteres. La prueba de W4 se hizo independiente de los datos de otras pruebas (cuenta solo sus tareas de calendario). Las dos cadenas pasan.
- [VERIFIED — CI PG17] [Run #44974572228](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44974572228): ambos jobs PASS con 001–021.
- [VERIFIED — ALOJADO] **021 aplicada**; paridad 21/21; prueba PR2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr2.md).

- [VERIFIED — LOCAL PG16] **Gate PR3:** `sql/022_scope_provenance_domains.sql` (DECISIONS PR3-01). Contenido:
  - R1 por dominio: `index()` mide 908 caracteres; con 8 dominios, 1,430.
  - Mapa de efectos entre áreas.
  - Procedencia uniforme en las filas R3.
  - `same` y tope de 2,400 caracteres por página.
  - Consultado / no consultado en `browse`, `about` e `index(dominio)`.

  `tests/pr3/scope_smoke.sql`: 5 bloques PASS. Todas las pruebas anteriores, adaptadas a `index(dominio)`, PASS en ambos órdenes de CI. 8 de 9 mutaciones detectadas. La que no se detecta («plegar también la llave o el orden») es equivalente: llave y orden nunca se repiten en una página.
  - Se corrigió una prueba frágil de PR: buscaba «555» en todo el JSON, incluido un UUID aleatorio.
- [VERIFIED — CI PG17] [Run #44976980093](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44976980093): ambos jobs PASS con 001–022.
- [VERIFIED — ALOJADO] **022 aplicada**; paridad 22/22; pruebas PR3 y PR2 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-pr3.md).

- [VERIFIED — LOCAL PG16] **W6a:** `sql/023_w6a_pilot_gate.sql` (DECISIONS W6a-01). Contenido:
  - piloto W6 con marca `{"pilot":"W6"}`;
  - rechazos en la captura;
  - límite de dominios;
  - interruptor de apagado;
  - 16 funciones pasan a `event_admitted`;
  - origen de cada claim.

  `tests/w6/pilot_gate_smoke.sql`: 7 bloques PASS. Todas las pruebas anteriores PASS en ambos órdenes de CI. 7 de 7 mutaciones detectadas.
- [VERIFIED — CI PG17] [Run #44982568563](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44982568563): ambos jobs PASS con 001–023.
- [VERIFIED — LOCAL PG16] **O1:** `sql/024_office_cases_documents.sql` (DECISIONS O1-01): núcleo de Office. `tests/o1/office_smoke.sql`: 7 bloques PASS; todas las pruebas anteriores PASS en ambos órdenes de CI; 10 de 10 mutaciones detectadas. [VERIFIED — CI PG17 + ALOJADO] **024 aplicada**; paridad 24/24; prueba O1 en alojado PASS con reversión por centinela y cero residuos. [Evidencia](evidence/2026-11-21-hosted-o1.md).
- [VERIFIED — ALOJADO] **023 aplicada**; paridad 23/23; prueba W6 en alojado PASS con reversión por centinela y cero residuos; piloto W6 abierto. [Evidencia](evidence/2026-11-21-hosted-w6a.md).

## 2. Qué quedó a medias

- La detección por servidor cubre alias compartidos solo en interpretaciones versionadas. Las capturas con `raw_payload.work` y sin interpretación no abren pregunta: siguen el camino histórico `WAITING_IDENTITY`. Un alias único **no** se resuelve automáticamente; eso requeriría una regla aprobada.
- La pregunta original de la revisión 1 alojada no se migra a la bandeja (el evento ya está `DONE`).


- Un **alias único** (que nombra a una sola entidad) sigue sin pregunta ni propuesta: el evento espera en `WAITING_IDENTITY` hasta que un agente envíe la revisión con el nombre real. No se resuelve en automático (B2-03/W2-01).
- Las capturas con `raw_payload.work` y sin interpretación no generan propuestas: solo las interpretaciones versionadas.

- Quién decide una `DECISION` es texto libre; no se liga todavía a una persona u organización de Identity.
- Los claims anteriores a 017 no tienen `kind` y siguen apareciendo como hechos sin tipo.
- La copia real a Google Calendar no se ha ejecutado: la cola y los recibos se probaron con IDs ficticios. Una prueba con un calendario real requiere autorización (son datos sintéticos en un calendario real).
- El colchón de traslado es fijo (45 min); el cálculo por dirección espera a W6.
- `confirmed` en la procedencia todavía no se asigna (PR3-01); las visitas admitidas por respuesta del propietario figuran como `reported`.
- `about()` lista todas las áreas en su alcance; con muchos dominios convendrá resumirlo por dominio.
- **Riesgo aceptado** (P-E2E-03b-R1): el gateway por agente quedó pospuesto por decisión del propietario. Cualquiera con acceso al proyecto Supabase (el conector MCP) lee y escribe todo. Las tablas están revocadas para `anon`/`authenticated`, así que la API pública no las expone.
- Un evento en `INCIDENT` (por ejemplo, un ticket leído con la unidad equivocada) no se reprocesa con una nueva revisión sobre el mismo evento: hay que capturar de nuevo. Es el comportamiento heredado de F2; revisar si conviene permitir la reinterpretación de incidentes.

## 3. Siguiente paso exacto

**→ Siguiente bloque (2026-11-24, propietario):** ejecutar [`prompts/2026-11-24-codex-finance-office-030-032.md`](prompts/2026-11-24-codex-finance-office-030-032.md). Contiene Finance 030, Office personal 031 y correcciones de factura 032. Contexto: la primera factura real **INV-00101-606B Bracewood** (`office.invoice` 270f4568-…) se emitió el 2026-11-23. Ese mismo día el propietario decidió que el cliente sea **Clear River**, no Stephen (evento `chat:2026-11-24:inv-00101-rebill-clearriver`); 032 debe reemitirla. Mientras esté en piloto, el envío oficial sigue saliendo por Invoicer. Destinatarios: regla `work/clearriver_invoice_email` v2.

1. ~~Criterio 4 del Bloque 2~~ **PASS 2026-11-21** ([evidencia](evidence/2026-11-21-b2-criterion4-context-free-agent.md)); Bloque 2 cerrado. El probe no se cambia: detenerse antes del bootstrap es Progressive Retrieval (B2-03).
2. Opcional, para probar la bandeja de punta a punta: desde ChatGPT, capturar un evento ficticio que diga solo «el calentador» en LAB-A y comprobar que otro agente encuentra la pregunta en `confirmation_inbox()`.
0. Uso real: el propietario manda capturas de Work; el agente las captura con `{"pilot":"W6"}` (captura de pantalla: texto en `raw_text`, `image_sha256` en el payload). Observar con datos reales los umbrales de `browse` y las preguntas a la bandeja.
1. **Gate O3** (factura desde Work) **aplicado** (026, PR #51, DECISIONS O3-01; paridad 26/26, [evidencia](evidence/2026-11-21-hosted-o3.md)). **O4** (027, PR #53, DECISIONS O-04) aplicado: cargos fijos propuestos al propietario y cobro en tramos de 30 minutos; paridad 27/27 ([evidencia](evidence/2026-11-22-hosted-o4.md)). **O5** (028, PR #54, O5-01) aplicado: factura ligada a una persona de Identity; paridad 28/28 ([evidencia](evidence/2026-11-22-hosted-o5.md)). Falta para el uso real: el propietario guarda el emisor (`office.set_issuer`), decide el corte con invoicer.ai y se arma el borrador de Gmail con el PDF. Diseño original: tarifario O-02 con vigencias; factura = horas confirmadas × tarifa del tipo de trabajo + materiales; no sale si el trabajo no está `DONE` (O-03); PDF con `tools/office/invoice_pdf.py`; correo como borrador en Gmail. Las facturas reales entran con `{"pilot":"W6"}` (W6b-01). Después, O2 (archivo en Drive).
2. Otros gates de W6, cada uno con aprobación: direcciones y traslado, y extracción confiable de capturas. El gateway por agente está pospuesto (P-E2E-03b-R1).
3. Siguiente gate: **W6** (datos reales). Requiere **autorización expresa separada** del propietario.
4. Datos y direcciones reales siguen **bloqueados** hasta autorización expresa separada.
