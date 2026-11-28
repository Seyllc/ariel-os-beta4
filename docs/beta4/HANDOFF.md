**Actualizado 2026-11-27 20:50 (America/Chicago) por Claude Opus 5.5.** Rama `therapy/t1-episodes` (sobre `fix/041-rls-parity`, PR #64 aún sin fusionar): gate **T1** (042) y ampliación de W6 a Therapy (043). **042 y 043 aplicadas en alojado** con autorización del propietario (19:38 CST); T1 PASS en alojado dentro de una transacción revertida, cero residuos; W6 cubre work, identity, office, finance, therapy. Local PG16: cadena limpia 001–043 y regresión por etapas PASS. Orden en el historial alojado: `canonical_039_enable_rls…` (= repo 041), `039_office_zero_amount_lines`, `040_office_no_charge_label`, `canonical_042_therapy_episodes`, `canonical_043_pilot_widen_therapy`. **Siguiente paso exacto:** fusionar #64 y este PR (autorización del propietario); texto de las reglas del modo terapeuta para aprobación; T2 (intervenciones y aplicaciones, con definiciones copiadas de Beta 3 de base a base).

**Actualizado 2026-11-27 20:00 (America/Chicago) por Claude Opus 5.5.** Rama `docs/therapy-v1-design` (solo documentos): diseño de Therapy v1 ([THERAPY_V1](THERAPY_V1.md), DECISIONS T0-01) y requisitos de aislamiento entre agentes marcados como sustituidos. PR #64 (RLS 041) con 🟢 del propietario y CI PASS, **fusión pendiente**: al agente se le negó el merge en esta sesión. **Siguiente paso exacto:** con el diseño aprobado, T1 (dominio `therapy`, episodio, afirmaciones, reglas del dominio) en una rama nueva.
**Actualizado 2026-11-27 19:40 (America/Chicago) por Claude Opus 5.5.** `main` = `ddb25c1` (PR #63 fusionado con autorización del propietario, CI PG17 PASS). Rama `fix/041-rls-parity`: `sql/041` refleja la RLS ya aplicada en alojado como `canonical_039_enable_rls_all_domain_tables` (DECISIONS P5-01). Local PG16: cadena limpia 001–041 + todas las pruebas PASS; 74/74 tablas con RLS. **Siguiente:** diseño de Therapy (sin migraciones) y alineación de documentos al alcance de un solo propietario.

**Actualizado 2026-11-27 19:00 (America/Chicago) por Claude Opus 5.5.** Rama `office/zero-amount-lines`: gate **O10** (039–040), líneas FLAT en 0, «NO CHARGE» en el correo y factura sin líneas facturadas. **039 y 040 aplicadas en alojado antes de Git** con autorización del propietario (18:40 y 19:18 CST); el texto aplicado es el del archivo sin el encabezado de comentarios (paridad de funciones, no de bytes del archivo: NO VERIFICADO byte a byte). Local PG16: cadena limpia 001–040 + todas las pruebas PASS; O10 falla sin 039. CI PG17: NO VERIFICADO hasta el PR. Dato real: INV-00105-313 Magnolia Dr en $0, línea FLAT 0, destinatarios por regla y liberada (🟢 18:46 CST); borrador en Gmail con el PDF (sha256 9ceb8639…). **Siguiente paso exacto:** cuando el propietario lo envíe, `office.record_invoice_sent` y archivo en Drive (regla `drive_archive`). Ver DECISIONS O10-01.

**Actualizado 2026-11-26 21:30 (America/Chicago) por Claude Opus 5.5.** `main` = `fddaac1` (PR #60 y #61 fusionados), migraciones 001–038 iguales en alojado. Rama `office/o2-drive-archive`: gate **O2** sin migración; **Office v1 cerrado** (DECISIONS O2-01). Piloto W6 abierto: work, identity, office, finance.

# HANDOFF — Ariel OS Beta 4

**Actualizado 2026-11-26 20:55 (America/Chicago) por Claude Opus 5.5.** Rama `claude/037-owner-identity`, encima de `fix/036-done-visits-event-attention` (PR #60), PR #61: gate **W8**, nodo del propietario en el índice. **037 aplicada en alojado antes de Git** con autorización del propietario (20:38 CST); 038 (corrección de orden) aplicada con 🟢 (20:53 CST); paridad exacta 38/38; W8 PASS en alojado con cero residuos. Fusionar #60 antes que este PR.

**Actualizado 2026-11-26 (America/Chicago) por Claude Opus 5.5.** Rama `fix/036-done-visits-event-attention` (PR #60, CI PG17 PASS): gate **W6-exit parte 1** (036), **aplicada en alojado** `lgobfwjdtdnbwcarnlil` con autorización del propietario (00:39 CST), paridad exacta 36/36. **Work validado con datos reales:** tres ciclos completos ticket → visita → horas → factura → cheque → PAID (INV-00101, 00103, 00104; cheques del 2026-11-25). Piloto W6 abierto: work, identity, office, finance. **No cerrar W6:** cerrarlo es el kill switch y apaga toda captura real.

**Actualizado 2026-11-24 (America/Chicago) por Claude Opus 5.5.** `main` = `f217cc4` (PR #58 fusionado): migraciones 001–034, **iguales en alojado** `lgobfwjdtdnbwcarnlil`. Piloto W6 abierto: work, identity, office, finance. Rama `office/035-price-list-and-invoice-email`: gate **O9** (035, **aplicada en alojado** con 🟢 del propietario 21:36 CST, paridad exacta, O9 PASS en alojado con cero residuos), precios que solo fija el propietario, con historia, y correo de factura generado en la base (problemas 3 y 5 del reporte; el 4 lo descartó el propietario). Arranque de agentes: `select public.ariel_os_probe();` → `select foundation.index();`. **Beta 3 intacto.**

## 1. Qué quedó hecho y verificado

- [VERIFIED — ALOJADO + DRIVE] **O2 (sin migración):** los cuatro PDFs enviados están en Drive (`Ariel OS/Office/Invoices/2026`), con sha256 idéntico al de su versión, y registrados con `office.add_location` (GDRIVE). Regla de Office `drive_archive` v1. **Office v1 cerrado.** Ver DECISIONS O2-01. [Evidencia](evidence/2026-11-26-hosted-o2-drive-archive.md).

- [VERIFIED — CI PG17 + LOCAL PG16 + ALOJADO] **W8 (037–038):** `foundation.owner_identity`, `foundation.set_owner_identity`, `owner` en `foundation.index()`/`bootstrap()`; `tests/w8/owner_identity_smoke.sql`. Cadena limpia 001–038 y regresión por etapas PASS en local; la prueba encontró un defecto de 037 que corrige 038. CI PG17 PASS ([run](https://github.com/Seyllc/ariel-os-beta4/actions/runs/45930600927)). Ver DECISIONS W8-01. [Evidencia](evidence/2026-11-26-hosted-037-owner-identity.md).

- [VERIFIED — CI PG17 + LOCAL PG17 + ALOJADO] **W6-exit parte 1 (036):** las visitas DONE dejan de reservar colchón y ya no caen bajo la exclusión (`visit_booking.firm`); `work.overdue_visits`; `foundation.event_uses`, `event_attention`, `close_as_context`, `event_note`, `reopen_incident`. Datos reales: 815C y Rolling Oaks mañana reabiertos → DONE; 8 eventos de contexto cerrados con nota; `event_attention(0)` = 1 (Teasley). Ver DECISIONS W7-01. [Evidencia](evidence/2026-11-26-hosted-036-w6-exit.md).

- [VERIFIED — LOCAL PG16; CI en el PR] **O9 (035, PROPUESTO):** `sql/035_office_prices_and_invoice_email.sql` + `tests/o9/prices_email_smoke.sql`. Suite completa PASS en la cadena limpia 001–035; 8 de 8 mutaciones detectadas. El fixture de O8 usa `office.set_charge` cuando existe. Ver DECISIONS O9-01. [VERIFIED — ALOJADO] [Evidencia](evidence/2026-11-24-hosted-o9.md).

## 1. Qué quedó hecho y verificado

- [VERIFIED — LOCAL PG16; CI en el PR] **O8 (034, PROPUESTO):** `sql/034_office_editable_draft_invoices.sql` + `tests/o8/editable_drafts_smoke.sql`. Las 21 pruebas pasan en la cadena limpia 001–034; 8 de 8 mutaciones detectadas. Ver DECISIONS O8-01. **Aplicado en alojado** 2026-11-24 (paridad exacta, O8 PASS con cero residuos). [Evidencia](evidence/2026-11-24-hosted-o8.md).

- [VERIFIED — CI PG17 + LOCAL PG16] **FN1 / O6 / O7 / 033** en la rama `office/030-032-finance-personal-corrections` (PR #57). Ambos jobs de CI PASS ([run de 4e955c8](https://github.com/Seyllc/ariel-os-beta4/actions?query=branch%3Aoffice%2F030-032-finance-personal-corrections)); 20 pruebas PASS en la cadena limpia 001–033; 12 de 12 mutaciones detectadas (más una equivalente, documentada en la evidencia).
  - `sql/030_finance_payments.sql` + `tests/fn1/payments_smoke.sql`: pagos, asignaciones, anulaciones, saldo calculado (`finance.invoice_balance`), antigüedad por *Billed To* (`finance.receivables_aging`), `payments` y `balance_due` en el payload.
  - `sql/031_office_personal_cases.sql` + `tests/o6/personal_cases_smoke.sql`: ubicación del original, extractos que confirma el propietario, desenlace de plazos, renovaciones propuestas, `office.agenda`, `office.case_brief`. Solo casos hipotéticos.
  - `sql/032_office_invoice_corrections.sql` + `tests/o7/invoice_corrections_smoke.sql`: anular/reemitir (mismo número si nunca se envió), una factura vigente por trabajo, líneas FLAT, tipos de relación nuevos (`identity.propose_predicate`), destinatarios. Nueva área `office.invoices`; `office.cases` conserva el proceso de papeles. PDF: cantidades con dos decimales.
  - `sql/033_pilot_widen_finance.sql`: W6 cubre Finance (propietario, 2026-11-24 04:17 CST: «si»).
  - Cambios a pruebas anteriores, justificados: PR usa el dominio ficticio `savings` (finance ya es real); W6b compara con los dominios actuales del piloto.
- [VERIFIED — ALOJADO] **030–033 aplicadas** el 2026-11-24 con paridad exacta (sha256 = archivos). FN1, O6 y O7 PASS en alojado con reversión por centinela y cero residuos. Operaciones reales: INV-00101 reemitida a Clear River (e824ef27, mismo número; la original 270f4568 queda VOIDED), destinatarios según la regla v2, tipo `vendor_for` y Mark Jones → Clear River. [Evidencia](evidence/2026-11-24-hosted-fn1-o6-o7.md).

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

- La antigüedad agrupa por *Billed To*. Si todas las facturas van a Clear River, no distingue por dueño de propiedad; para eso habría que ligar cada sitio a su dueño.
- `office.agenda` deja fuera los casos sensibles salvo `include_sensitive=>true`; `case_brief` sí los abre cuando se pide el caso por su clave.
- Una factura anulada sin reemitir bloquea un borrador nuevo para ese trabajo: se corrige con `office.reissue_invoice`. Reemitir no cambia líneas; para eso hace falta otra decisión.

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
- ~~Un evento en `INCIDENT` no se reprocesa~~ → resuelto en 036: `foundation.reopen_incident(evento, razón, agente)` después de corregir la causa.
- `WAITING_INTERPRETATION` sigue contando los eventos usados por Office, Finance o Identity: el estado técnico no se reescribe. Lo que necesita atención es `foundation.event_attention(24)`.
- **218 Teasley resuelto (2026-11-26 01:12 CST):** válvula reabierta → DONE 19:30–23:10 (inicio confirmado por el propietario); diagnóstico DONE 17:03–17:24 con el Maps Timeline que compartió el propietario (evento `f4162d8c…`, texto + sha256 de la imagen). `event_attention(0)` = 0, `overdue_visits(0)` = 0.
- La cola de calendario conserva un UPSERT viejo del diagnóstico de Teasley (17:00–19:00): una visita que pasa de CONFIRMED a DONE no anula la tarea de calendario pendiente. Revisar en el próximo bloque.
- [VERIFIED — ALOJADO] 2026-11-26 01:15 CST: el propietario confirmó las 8 marcas de hora («Si están bien»), un evento `owner_confirmation` por marca. Bandejas en cero: `event_attention`, `overdue_visits`, `time_mark_inbox`, `confirmation_inbox`.

## 3. Siguiente paso exacto

1. El propietario revisa y fusiona el PR de `office/o2-drive-archive` (solo documentación; lo real ya está hecho).
2. **Siguiente dominio: Therapy** (decidido para después de Office). Empezar por el diseño, sin migraciones, a partir de la visión que compartió el propietario el 2026-11-23; sin muros de acceso entre dominios (decisión del propietario).
3. Work, en paralelo y solo con uso real: el propietario decide si adopta los criterios de estabilidad de W7-01. Agregar como criterio que la cola del calendario no quede con tareas viejas: hoy hay 3 tareas y 1 recibo (un DELETE del 2026-11-23 y el UPSERT viejo del diagnóstico de Teasley siguen pendientes). Teasley sigue abierto: cita el viernes, hora sin confirmar.
4. Cada factura nueva: PDF → Drive → `office.add_location`, según la regla `drive_archive`.
5. Después: GPS (direcciones y traslado) con aprobación; antigüedad por dueño de propiedad si se pide; gateway por agente sigue pospuesto (P-E2E-03b-R1).
