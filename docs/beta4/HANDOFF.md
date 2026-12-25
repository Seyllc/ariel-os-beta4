# HANDOFF — Ariel OS Beta 4

**SupaBridge · propuesta en revisión.** [Contrato de dispositivos 0.1](DEVICE_INGEST_V0_1.md). Revisado el envío Android 49bad16. Pendientes Identity, firma, cuotas y pruebas aisladas. Sin despliegue ni cambios de esquema.
**Checkpoint documental 2026-12-14 (CST), ChatGPT:** incidente de borradores Office corregido y verificado en Gmail; causa raíz no confirmada. Sin modificaciones de esquema, renderers ni datos de facturas; ver [evidencia](evidence/2026-12-14-office-draft-details-incident.md). El checkpoint anterior se conserva a continuación.

**Actualizado 2026-12-13 01:45 CST por Claude en la rama `claude/rv1-rule-validity` (PR #137).** La última migración canónica en Git es **073**, aplicada en alojado como `canonical_073_owner_rule_validity_fixes` con autorización del propietario, B1 previo y PAR-01 coincidente antes/después ([evidencia](evidence/2026-12-13-rv1-1-073-hosted.md)). **B1:** `load_rows.sql` rechaza la evidencia real de Profile del carril W6; corregir antes del próximo respaldo. Base anterior: conciliación de ChatGPT sobre `main` `cb3dda6` (#135) con 071. Profile tiene carril real W6, dueño enrolado y políticas iniciales registradas; su primera admisión y aportación real con recibo verificable sigue siendo el último gate funcional sin evidencia de cierre en Git. EDL1.5 está en piloto natural.

Este documento distingue el estado vigente de los checkpoints históricos. **No se borró su trazabilidad**: [HANDOFF íntegro inmediatamente anterior a esta conciliación](https://github.com/Seyllc/ariel-os-beta4/blob/cb3dda6cda7d7424a1b4fc2eb865b48461442f10/docs/beta4/HANDOFF.md), [HISTORY](HISTORY.md), [DECISIONS](DECISIONS.md), [ROADMAP](ROADMAP.md) y evidencias enlazadas. Los recuentos operativos históricos no describen necesariamente la situación de hoy. Git es autoridad de diseño/código; el conector de Beta 4 es autoridad de contexto vivo.

## 1. Qué quedó hecho y verificado

### B1-R — restauración de Profile real, rama `claude/b1-profile-real-restore`, 2026-12-17 18:00 CST, Claude

- 🟢 del propietario (17:39 CST, chat de Claude) para reparar B1. Es un tramo aparte de Work: no hay migraciones, solo la herramienta, las pruebas y CI.
- `tools/backup/load_rows.sql`: la validación de procedencia de `profile.evidence` refleja `profile.record_source` (070): el carril sintético cita `profile_fixture` y el carril `pilot:<P>` cita eventos con ese piloto sin marca sintética. El hash, el origen y la hora se siguen comparando. Las tablas `profile_runtime` no están en el respaldo y se vacían al cargar, así que su comprobación de tablas vacías no cambia.
- [VERIFIED — LOCAL PG16]:
  - Se construyó la cadena limpia 001..073 con las pruebas de `clean-build`, el fixture de `contributions` conservado y el fixture nuevo `tests/b1/profile_real_fixture.sql`: una contribución ficticia `pilot:W6`, conservada.
  - **Sin el arreglo:** B1 RESTORE FAIL «invalid Profile provenance or ancestry», con lo que se reproduce el defecto.
  - **Con el arreglo:** B1 RESTORE PASS (114 tablas, 4351 filas, evidencia sintética 3 y pilot:W6 1) y `restored_delivery` PASS.
  - **Fila real manipulada** (`tests/b1/tamper_profile_evidence.py`): la restauración se rechaza.
- [VERIFIED — CI] [Run 50186164579](https://github.com/Seyllc/ariel-os-beta4/actions/runs/50186164579), PR #147: los tres trabajos SUCCESS, incluidos B1R FIXTURE PASS, B1 RESTORE PASS con el carril real y el rechazo de la fila manipulada.


### Integración 074–076 — relevo GPT, 2026-12-17

- Propietario autorizó respaldo y despliegue en orden limpio (074, 075, 076). Se integra preservando los commits de #142, #143 y #146 con main B1-R. [Sala #144](https://github.com/Seyllc/ariel-os-beta4/issues/144).
- B1 alojado: Claude reportó RESTORE PASS 114 tablas/10493 filas a partir de main 0379dbc; evidencia propuesta #148. Hardening adicional: predicado de procedencia IS NOT TRUE y negativos pilot ausente/nulo. Aún NO VERIFICADO en CI de esta combinación.
- WF0: añade comparación 075/076 de firmas e invocables, prueba de trabajo existente/timeline y recibo/proyección de corrección. NO VERIFICADO hasta nueva CI. Banco FROZEN y evaluación de modelo no ejecutados; no declararlos PASS.
- No se ha aplicado ninguna migración alojada de esta integración. Confirmar CI, B1 fresco RESTORE PASS, PAR-01 y orden 074→075→076 antes de aplicar.

### WF0-G0 — Work contracts + connector signatures (076), rama `claude/work-g0-contracts`, 2026-12-17 17:20 CST, Claude

- Autorización del propietario (🟢 de las 17:04 CST, chat de Claude): contenido C1–C6 con las correcciones de GPT (#144, turno 17) y rama local con CI. **No** autoriza aplicación en alojado, fusión ni pruebas con modelo.
- `sql/076_work_g0_contracts.sql` cambia textos de contrato de `work.facts`, `work.jobs`, `work.hours` y `foundation.events`, y `foundation.connector_signatures` (añade punteros R3/R4 sin ampliar lo invocable). El 076 es provisional: la rama se apila sobre #143 (074/075) solo para mantener la numeración contigua.
- [VERIFIED — LOCAL PG16]:
  - cadena limpia 001..076 con todas las pruebas del trabajo `clean-build`: todos los marcadores presentes, y WF0 G0 PASS;
  - R2: work.facts 2417, work.jobs 1527, work.hours 2032 y foundation.events 2493 (de 2500);
  - firmas: ninguna perdida, todas invocables, y `find_job` se puede llamar por el conector con los nombres de su firma;
  - `claim_review` con la forma documentada, por el conector; una segunda corrección vieja se rechaza (23505);
  - B1 RESTORE PASS local (114 tablas);
  - la prueba falla sin 076.
- [VERIFIED — LOCAL PG16] La reversión `sql/rollback/076_work_g0_contracts_down.sql` (no canónica) deja contratos, función y firmas idénticos a 001..075 (md5).
- [VERIFIED — CI] [Run 50181302762](https://github.com/Seyllc/ariel-os-beta4/actions/runs/50181302762), PR #146: los tres trabajos SUCCESS. Son la cadena limpia PG17 001..076 con WF0 G0 PASS y B1, la regresión histórica por etapas PG17 y las huellas PAR-01 en PG16, hasta 076.

### Office — excepción de cantidad facturable (075, propuesta 2026-12-14)

- [IMPLEMENTED — BRANCH] 075 agrega `billing_override_event_id` a `office.invoice_line`, helper compartido y parches exactos a draft/edit/reissue. La regla O-04 predeterminada no cambia; la excepción captura decisión acotada al trabajo/factura y cantidad, no altera Work o tarifas ni posibilita editar una factura enviada.
- [NO VERIFICADO — SQL] Pruebas sintéticas de default, cantidad exacta, evento no autorizado o de otro caso, cantidad distinta, minutos reales falsos, replays, auditoría, reemisión y regreso al default; en CI limpio/escalonado; sin PostgreSQL local.

### Office — integridad documental (074, propuesta 2026-12-14)

- [VERIFIED — LOCAL PYTHON] 16 pruebas pasaron; 2 omitidas porque requieren la base sintética de CI. Casos nuevos: detalle de labor/materiales/pagos/notas en HTML y texto, cero cargos, `verify_invoice_draft` rechaza cuerpos incompletos, PDF/recibo incorrectos, destinatario incorrecto y bundle obsoleto.
- [IMPLEMENTED — BRANCH] 074 reemplaza ambas funciones de correo sin cambiar firmas; devuelve `payload` exacto y `bundle_sha256`. El contrato instruye verificar MIME guardado, adjuntos y vigencia antes de reportar completo; no envía automáticamente.
- [CI 201] Huellas PG16 PASS; primera cadena PG17 detectó exceso de presupuesto R2 Office (2705 chars); contrato 074 compactado, CI nuevo pendiente.
- [NO VERIFICADO — SQL] Prueba sintética de contenido, snapshot y paridad incorporada a CI PG17/PG16 y regresión escalonada; no hay Postgres local disponible. Sin despliegue; no se cambian facturas reales.


### Office — incidente de detalle de factura ausente en borradores (2026-12-14)

- [VERIFIED — GMAIL] Dos borradores existentes omitían el desglose y notas en ambos cuerpos MIME, aunque conservaban sus PDFs. Corregidos sobre los mismos borradores con el detalle íntegro del PDF y el renderer HTML del repo; lectura posterior de ambos cuerpos PASS; tres adjuntos byte-idénticos, destinatarios/asuntos intactos, estado DRAFT; ningún envío. [Evidencia](evidence/2026-12-14-office-draft-details-incident.md).
- [VERIFIED — GIT] El renderer HTML canónico sí incluye las líneas y notas; el fallback de texto Python no las incluye. No se verificó el camino original de generación ni se modificó código o Supabase. La causa raíz del HTML abreviado y la prevención siguen pendientes.

### RV1.1 — correcciones a 072 tras la revisión de #137 (073), 2026-12-13 01:45 CST, Claude

- [VERIFIED — ALOJADO, 2026-12-13 02:31 CST] `canonical_073_owner_rule_validity_fixes` aplicada con autorización; PAR-01 antes/después coincidente; F4 `owner_rule_list` y `index` comprobados. [Evidencia](evidence/2026-12-13-rv1-1-073-hosted.md).
- [VERIFIED — LOCAL PG16 y CI] `sql/073_owner_rule_validity_fixes.sql`, aditiva; 072 no se editó ni se reaplica. Cadena limpia 001..073 y suite canónica completa en PG16 local: RV1 PASS, RV1.1 PASS, RV1.1 OFFICE PASS, RV1.1 R1 PASS, X2 PASS, P5 PASS, SAFEUPDATE GUARD PASS, PRF REAL LANE PASS, B1 PASS, EDL4 PASS, THREE PROPERTIES ACCEPTANCE PASS. CI PG17/PG16 de la rama: NO VERIFICADO al escribir esto.
- P1 vigencia: `set_owner_rule` agrega `p_permanent` (por omisión false). Editar sin fecha conserva la vigencia; renovar exige `p_valid_until`; promover exige `p_permanent => true`; editar una vencida sin decidir se rechaza; la repetición idéntica devuelve la versión vigente.
- P1 presupuesto: `check_rule_budget` ya no limita el almacenamiento de temporales (solo permanentes: 1300, CORE 6/650). El límite pasa a la presentación de R1: 3 reglas y 600 caracteres, la más próxima a vencer primero; si se omiten, `temporary_more` da total, mostradas, ruta y "léelas antes de actuar".
- P2 rutas: `foundation.owner_rule_list(status, scope)` (R3) con `ref` versionada y vigencia; textos de un dominio SENSITIVE solo si se pide ese scope; en `connector_extra`. `expired_rules` y `temporary_more` apuntan a ella.
- P2 Office: `set_invoice_recipients` exige que la regla citada esté ACTIVE (uso presente); los destinatarios ya registrados conservan su versión.
- `valid_until` es un instante. Si el propietario nombra un día, se envía el final de ese día en America/Chicago (23:59:59). `m_state_change_watch` conserva su instante 2027-01-12 00:55 (30 días, según se acordó).

### RV1 — reglas con vigencia (072), 2026-12-13 01:20 CST, Claude

- [VERIFIED — ALOJADO] `canonical_072_owner_rule_validity` aplicada con autorización del propietario. PAR-01 antes y después coincidentes (F_code, C, V, T, K, I, CONTRACTS). Reglas temporales globales en `bootstrap.temporary_rules`; primera: `m_state_change_watch` hasta 2027-01-12. Contrato semántico RV1-01 en DECISIONS. [Evidencia](evidence/2026-12-13-rv1-072-hosted.md). Rama `claude/rv1-rule-validity`, PR pendiente de autorización para fusionar.

### Estado de desarrollo y conexión

- [VERIFIED — GIT, 2026-12-13] Repositorio privado `Seyllc/ariel-os-beta4`, `main` en `cb3dda6`. #135 fusionado: migración de datos de Beta 3 anotada como pendiente, sin prioridad decidida. No implica que se haya iniciado ni autorizado una migración.
- [VERIFIED — CONECTOR VIVO, 2026-12-13] ChatGPT hizo `bootstrap` por F4 en `lgobfwjdtdnbwcarnlil`: respuesta ok, sistema Ariel OS Beta 4, protocolo v5, agente chatgpt; W6 anuncia work, identity, office, finance, therapy, health, personal y profile. `index(profile)` responde ok y expone las tres áreas learning, retrieval y consumption. No se hizo ninguna escritura ni se accedió a datos privados de esos dominios para esta conciliación. SPM de Claude apunta a Beta 4 desde 2026-12-11 según #135; no se volvió a comprobar desde Claude.
- Arranque operativo: F4 `bootstrap` y las reglas del propietario; abrir exclusivamente los dominios pertinentes mediante `index`. Para escribir, leer contrato, consultar lo que ya existe y usar `call` con recibo. No sustituir el conector por SQL libre ni escribir a Beta 3.
- [VERIFIED — GIT] #134 está fusionado (`d2ac528`); su HEAD `e5b6a294` tiene los tres checks concluidos con success: huellas PG16 (066, 067, 069, 070, 071), cadena limpia PG17 001–071 y regresión histórica PG17 por etapas. `sql/071_safeupdate_where.sql` es el último archivo canónico. Fuente: [checks del commit](https://github.com/Seyllc/ariel-os-beta4/commit/e5b6a294f533d95d5f6a4a3edf2bc2c467b5e742/checks).

### Profile: PRF-01–04 y carril real

- [VERIFIED — GIT] Diseño conceptual y aprendizaje colaborativo #117–120, persistencia sintética 065 (#121), diseño de autoridad #122, P3a/P3b 066–067 (#126), recuperación/consumo #125 y 068–069 (#128, `5ff1d29`). Pruebas de laboratorio con fuentes sintéticas: cadena limpia y escalonada, P3/P5, F4/Auth y B1. Referencias: [diseño Profile](PROFILE_DESIGN.md), [diseño físico](PROFILE_PHYSICAL.md), [autoridad](PROFILE_P3.md), [pruebas](PROFILE_P3_TESTING.md), [recuperación y consumo](PROFILE_RETRIEVAL_CONSUMPTION.md) y [pruebas de recuperación](PROFILE_RETRIEVAL_TESTING.md).
- [VERIFIED — ALOJADO, evidencia 2026-12-11] 065–069 aplicadas con autorización, texto canónico exacto, ensayo previo sobre copia restaurada, PAR-01 antes/después, F4 redesplegado y respaldos restaurados. #131 fusionado. [Evidencia 065–069](evidence/2026-12-11-profile-065-069-hosted.md).
- [VERIFIED — ALOJADO, evidencia 2026-12-11] #132 (`c6d4a53`) implementó 070, carril real `pilot:W6`, admisión de fuentes derivada de contratos, políticas por faceta, autoridad directa y suspensión. Ensayo sobre copia restaurada, PRF REAL LANE PASS y P5 PASS; aplicación canónica, PAR-01 coincidente antes/después, F4 comprobado, B1 previo y posterior RESTORE PASS. [Diseño y activación](PROFILE_REAL_LANE.md), [evidencia 070](evidence/2026-12-11-profile-070-hosted.md). El alcance elegido incluye Personal, Health y Therapy y Finance en NORMAL, con límites de procedencia, pertinencia y salida externa; no equivale a admitir toda fuente automáticamente.
- [VERIFIED — ALOJADO, evidencia 2026-12-11] Alta directa del propietario en Supabase Auth y enrolamiento del canal en 070. Primer intento de registrar políticas falló con HTTP 400; pg-safeupdate rechazaba DELETE/UPDATE sin WHERE dentro del canal de dueño. 071 agregó WHERE explícito a tres funciones, sin alterar semántica; prueba SAFEUPDATE GUARD falla sin 071 y pasa con 071. Aplicación autorizada de `canonical_071_safeupdate_where`, md5 y F_code coincidentes con base limpia; luego el dueño reenvió políticas correctamente. #133/#134 fusionados. Evidencia detallada: [checkpoint SAFE-01 anterior](https://github.com/Seyllc/ariel-os-beta4/blob/cb3dda6cda7d7424a1b4fc2eb865b48461442f10/docs/beta4/HANDOFF.md#safe-01--071-canal-de-dueño-roto-por-pg-safeupdate-2026-12-11-22312300-cst-claude).
- [VERIFIED — ALOJADO, evidencia 2026-12-11 22:49 CST] 144/144 decisiones iniciales de política registradas, versión 1, carril abierto, COMMUNICATION sin políticas (denegado). Las referencias antiguas a 128 eran un recuento previo discrepante; el resultado observado fue 144. Ruta de API con safeupdate realmente cargado comprobada. Respaldo B1 posterior con RESTORE PASS bajo revisión 071; evidencia en SAFE-01. Esto comprueba autoridad y configuración, no la primera contribución real ni calidad de consumo.
- Perfil está disponible en el índice vivo de hoy; **NO VERIFICADO en esta sesión** el conteo actual de fuentes/contribuciones, configuración administrativa actual, uso longitudinal o los recibos de una primera aportación real. No inferir ausencia de uso de que falte evidencia publicada.

### EDL1 y continuidad de ingesta

- [VERIFIED — GIT] #110–112: diseño, contrato de validación, modelo de seis relaciones y adaptador Work. #113–115 fusionados: 062 (descubrimiento/presentación/autorización), 063 (grupos Work y recibos W12), 064 (evaluación/revisión agrupada, graduación, suspensión y revocación); CI PG17 y B1 RESTORE PASS.
- [VERIFIED — EVIDENCIA ALOJADA HISTÓRICA, 2026-12-09] 062–064 aplicadas con autorización y las siete huellas PAR-01 coincidentes por etapa; contratos F4 comprobados; sin sembrar reglas ni simular evidencia de utilidad. EDL1.5 arrancó como piloto natural. Se recuperó íntegramente la [evidencia del despliegue EDL1](evidence/2026-12-09-edl1-hosted.md) de [PR #116](https://github.com/Seyllc/ariel-os-beta4/pull/116) para que no quedara únicamente en una rama. No equivale a validar el aprendizaje longitudinal ni a fusionar el PR original desfasado.
- [VERIFIED — ALOJADO, evidencia 2026-12-09] EU1 060: uso por dominio cierra eventos aplicados, incluidos mixtos con declaración de dominios; conciliación de eventos ya usados y pruebas de reversión. [Evidencia EU1](evidence/2026-12-09-eu1-hosted.md). W12 059: capturas de horas directas con procedencia, ETA pendiente, confirmaciones estructuradas y recibos; 10 marcas históricas conciliadas entonces. [Evidencia W12](evidence/2026-12-08-w12-hosted.md). Esa conciliación no es prueba de utilidad EDL1.
- F4 056–058: entrada única, identidad de agente por llave, contratos con firmas exactas, guardia de desfase y siguiente paso explícito ante captura no usada. Aplicados y probados antes de Profile. Ver [CONNECTOR](CONNECTOR.md) y evidencias [F4](evidence/2026-12-05-f4-hosted.md), [F4.1](evidence/2026-12-05-f4-1-hosted.md) y [F4.2](evidence/2026-12-05-f4-2-hosted.md).

### Respaldo, dominios y base estable

- [VERIFIED — ALOJADO, evidencia 2026-12-09–11] B1 061: respaldo propio, instantánea con conteo/hash por tabla, restauración comprobada; respaldos antes/después de 065–069, 070 y 071. Usar el checkout que corresponda a `backup.migrations`: 064 → `81a8b77`; 069 → `5ff1d29`; 070 → revisión compatible con 070; 071 → revisión compatible con la cadena 001–071 (incluida #134). No modificar el JSON para ocultar una discrepancia ni restaurar sobre producción. [BACKUP](BACKUP.md) y [evidencia inicial](evidence/2026-12-09-b1-backup-hosted.md).
- Foundation/Identity, Work funcional, Office v1, Finance, Therapy T1, Health H1/H2 y Personal P1 están implementados en las etapas previas; X1/X2 y pruebas de separación contextual. Evidencia histórica y pendientes detallados en el [HANDOFF anterior](https://github.com/Seyllc/ariel-os-beta4/blob/cb3dda6cda7d7424a1b4fc2eb865b48461442f10/docs/beta4/HANDOFF.md#1-qué-quedó-hecho-y-verificado). No se declara estable o completo un dominio solo por estar desplegado.

## 2. Qué quedó a medias

- **WF0-G0:** CI verde. Para aplicar en alojado hace falta una autorización aparte, B1 alojado con RESTORE PASS (la herramienta de restauración de Profile ya pasa en local con datos sintéticos; con datos reales sigue pendiente según este HANDOFF), PAR-01 antes y después, y regenerar la reversión con las filas alojadas si difieren. La renumeración depende del orden de #142 y #143.

- 075: CI y revisión pendientes; este PR se apila sobre el de 074 para mantener continuidad de migraciones e impedir conflictos en HANDOFF/CI. No fusionar o desplegar por separado fuera de orden. No se modificó una factura real.

- 074: esperar evidencia de CI (SQL, paridad, regresiones); ningún cambio en alojado. El agente Gmail debe consumir el contrato 074 y ejecutar lectura posterior; no existe bloqueo del envío manual.

- **Office / completitud de correo:** reparación operativa de dos borradores PASS; falta verificar la ruta original y diseñar/pruebas de regresión para igualdad semántica de payload, PDF, HTML y texto, más verificación del borrador guardado. La alternativa de texto del renderer requiere revisión, por separado de la omisión HTML. No se autorizó una nueva migración ni un cambio de contrato en esta tarea documental.

- **B1 / Profile real:** `tools/backup/load_rows.sql` exige que toda evidencia de Profile venga de un evento `profile_fixture` sintético; desde la primera aportación real W6 (2026-12-11 23:28 CST) la restauración falla con «invalid Profile provenance or ancestry» aunque los datos estén bien. Con la condición limitada a eventos sin `pilot`, RESTORE PASS (114 tablas, 8345 filas). Corregir la herramienta y su prueba en una tarea aparte antes de declarar bueno otro respaldo. Fase 2 del contrato RV1 (estado en dominios/capacidades) no aprobada.
- **RV1.1 / presupuesto de R1 — DECIDIDO (RV1-02):** el propietario eligió mantener 3 reglas / 600 caracteres de temporales en R1 (2026-12-13 01:41 CST). Peor caso medido: header 704, temporales 705, total 4076; la prueba RV1.1 fija el total en 4100.

- **Profile:** falta evidencia publicada del gate de admisión de una fuente real W6 y primera aportación real aprobada por el propietario, así como validación de recuperación C0/C1/C2, consumo con procedencia y recibos en sesiones reales. Verificar si ya ocurrió por contratos, no repetir ni volver a registrar políticas por rutina. PRF-05/importación histórica sigue sin autorización ni diseño concluido. No confundir datos de prueba con piloto real.
- **EDL1.5:** seguimiento natural, sin cierre longitudinal verificado. Revisión multiagente, utilidad posterior literal, casos independientes y ventana autorizada de 30 días; no forzar descubrimientos, atribuir utilidad al silencio ni asumir que una aplicación operativa demuestra aprendizaje. El PR #116 sigue abierto al momento de esta revisión; su evidencia quedó recuperada, no se fusionó esa rama antigua.
- **Recuperación general y precisión contextual:** prioridad alta después de Profile conforme al [ROADMAP](ROADMAP.md#recuperación-general-y-precisión-contextual--prioridad-alta-después-de-profile-2026-12-10-cst). Investigar identidad/relaciones, Progressive Retrieval, procedencia temporal y recuperación de correcciones EDL1 por separado. Causas técnicas y reproducción no verificadas; no duplicar hechos en Profile.
- **B1:** decidir frecuencia y automatización con el propietario. Último respaldo comprobado documentalmente: posterior a 071 del 2026-12-11; no se afirma que sea el último respaldo existente. Mantener política de revisión compatible.
- **Work:** validación real W12 con Claude/ChatGPT pendiente de evidencia independiente; W11 (duplicación de pendientes y retención por identidad) y captura de materiales necesitan reproducirse en versión actual. Lista de compras: [PR #123](https://github.com/Seyllc/ariel-os-beta4/pull/123) pendiente de integración; no fusionado ni implementado. Reconsultar bandejas, visitas, horas y facturas pertinentes por contratos; los conteos del 2026-12-09 y previos son históricos, no una lista actual de trabajos.
- **Therapy T2, Personal P2 y Health:** T2 (intervenciones y aplicaciones con momento de conciencia) requiere elección del propietario de definiciones históricas y revisión de diseño antes de SQL; P2 (rutinas, proyectos propios, ayudas) pendiente; defectos reportados de resumen de sueño (fragmentos/tiempo en cama frente a tiempo dormido) requieren diseño/pruebas. La captura terapéutica no se resuelve sin el propietario cuando corresponde; conservar privacidad.
- **Continuidad de F4 / ingesta:** medir errores, capturas que no terminan usadas y eventos que esperan interpretación/identidad; no tratar recuentos de otro día como actuales. Reutilizar entradas pendientes, no duplicar ni cerrar sin evidencia.
- **PORT-01:** [PR #107](https://github.com/Seyllc/ariel-os-beta4/pull/107) abierto, requiere conciliación contra main y revisión; visión de portabilidad y Development sin implementación aprobada. #130 fue cerrado sin merge, superado por #131–134; no retomar sus pasos antiguos. #123 y #107 no se fusionan como parte de esta conciliación.
- **Migración de Beta 3:** [#135](https://github.com/Seyllc/ariel-os-beta4/pull/135) integrado; pendiente explícito de ROADMAP, prioridad reservada al propietario. Pipeline completo → casos needs_interpretation uno y luego varios → migración real solo cuando corresponda; inventario, mapping, procedencia y ensayo sobre copia restaurada. Therapy y Profile conservan sus condiciones de autorización. Beta 3 inalterada, solo lectura.
- **Otros pendientes/risgos históricos:** criterios de estabilidad de Work no adoptados, semántica de estados de factura vs pago, riesgos de gateway y tipos regprocedure, cobertura indirecta y otros puntos registrados en el [checkpoint histórico](https://github.com/Seyllc/ariel-os-beta4/blob/cb3dda6cda7d7424a1b4fc2eb865b48461442f10/docs/beta4/HANDOFF.md#2-qué-quedó-a-medias). Revalidarlos cuando sean pertinentes, no abrir otro tramo automáticamente.

## 3. Siguiente paso exacto

- Una vez revisado e integrado 074, retarget del PR 075 a main, revisar checks y pedir autorización de integración/despliegue. B1 y PAR-01 antes/después; prueba de aceptación real solo con autorización y canal F4.

- Revisar PR de 074, confirmar CI verde y autorización antes de merge/despliegue; respetar B1 y PAR-01. El segundo tramo (cantidad facturable como excepción expresa) es independiente.

0. **B1:** reparación básica fusionada (#147), restauración real reportada en #148; nueva prueba fail-closed en integración. Exigir respaldo nuevo y restauración comprobada antes de migrar.
1. **Esperar la nueva instrucción del propietario para el diseño/tramo que desea iniciar.** No abrir ningún gate, rama de implementación, despliegue ni operación en producción por esta conciliación. Trabajar desde main actualizado, leer CORE, DECISIONS, FUNCTIONAL_REQUIREMENTS y el documento específico afectado; una tarea por rama.
2. Al retomar **Profile**, comprobar con contrato y recibo si hubo ya admisión real W6 y aportación aprobada; si no, elegir con el propietario una fuente pertinente, realizar el gate y verificar recuperación/procedencia/consumo conforme a los permisos, sin falsificar fuentes ni repetir enrolamiento. Registrar solo evidencia técnica publicable y respaldo compatible si corresponde. Si se comprueba el uso real, documentar el resultado antes de declarar el cierre.
3. En paralelo al uso cotidiano, **EDL1.5** observar fricción genuina y recuperar evidencia a favor/en contra; seguir los contratos de descubrimiento, autorización, entrega y revisión. No abrir adaptadores nuevos ni graduar sin criterios cumplidos. Revisar señales bajo demanda, sin rellenar métricas con casos sintéticos.
4. Cuando el dueño decida prioridad, abordar el bloque de recuperación transversal, lista de compras, portabilidad/Development, backup, T2/P2 o migración histórica conforme a sus gates. No convertir el orden de esta lista en una decisión de prioridad.

5. Cuando el propietario autorice la prevención de Office, reproducir con fixtures sintéticos la omisión de detalle, verificar la ruta de generación y comparar el HTML/texto canónico con el payload; proponer cambio de renderer y comprobación post-guardado con pruebas. No reemitir ni enviar los borradores corregidos sin instrucción.

**Alcance de la conciliación:** solo documentación y preservación de evidencia histórica. Se verificaron Git (PR, commits, SQL listado y checks de #134) y acceso por bootstrap/índice en el conector; no se ejecutaron pruebas SQL nuevas, auditorías PAR-01, restauraciones ni mutaciones alojadas. Conservamos las fuentes históricas y no atribuimos a la sesión actual comprobaciones realizadas por otros agentes.
