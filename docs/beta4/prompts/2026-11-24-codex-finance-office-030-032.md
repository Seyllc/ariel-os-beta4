# Bloque para Codex — Ariel OS Beta 4: Finance mínimo + Office personal

Proyecto Supabase: `Ariel OS Beta 4` (ref `lgobfwjdtdnbwcarnlil`). Última migración aplicada: `canonical_029_owner_rules`.
Este bloque añade **tres migraciones**: `canonical_030_finance_payments`, `canonical_031_office_personal_cases` y `canonical_032_office_invoice_corrections` (Parte C). Ejecutado por Claude el 2026-11-24 en el PR #57, más la 033 (W6 cubre Finance).
No tocar Beta 3. No modificar `draft_invoice` ni `release_invoice` salvo lo indicado.

## Convenciones existentes (respetarlas)

- Funciones `plpgsql` con `set search_path=''` y nombres totalmente calificados.
- Toda escritura recibe `p_source_event_id` y lo valida con `office.require_event(...)` (o su equivalente `finance.require_event`, que debe exigir un piloto que cubra `finance`).
- Historia append-only: nada se actualiza ni se borra. Las correcciones son registros nuevos que anulan o sustituyen a los anteriores.
- Los estados actuales se **calculan** (vistas o funciones), nunca se escriben a mano.
- Reintentar una misma operación devuelve `DUPLICATE`, sin crear un segundo efecto.
- Errores de validación con `errcode='22023'` y conflictos con `23505`, con mensajes claros en inglés, como el resto del esquema.
- RLS forzada y sin EXECUTE para `anon` ni `authenticated`, igual que en `office` y `work`.

---

## Parte A — `canonical_030_finance_payments`

### Contexto del dueño
- ClearRiver paga **por cheque**, normalmente un cheque por factura.
- Hasta hoy no ha habido pagos parciales, pero el modelo debe soportarlos sin cambiar el esquema.
- El tiempo de pago **varía según el owner de la propiedad**, así que la antigüedad de cada factura importa.
- Regla de dominio: **Office nunca da un pago por hecho.** Un pago solo existe si Finance lo registra con evidencia.

### Esquema `finance`
1. `finance.payment`: un pago recibido.
   - `id`, `payer_label` (texto), `payer_entity_id` (uuid nullable, Identity), `method` (`CHECK` por defecto; también `ACH`, `ZELLE`, `CASH`, `OTHER`), `amount numeric(12,2) > 0`, `received_on date`, `deposited_on date null`, `check_number text null`, `evidence_document_id uuid null` (→ `office.document`, por ejemplo la foto del cheque), `source_event_id`, `recorded_at`.
   - Unicidad: (`method`, `payer_label` normalizado, `check_number`) cuando hay `check_number`. Una captura duplicada del mismo cheque devuelve `DUPLICATE`.
2. `finance.payment_allocation`: qué parte de un pago se aplica a qué factura.
   - `payment_id`, `invoice_id` (→ `office.invoice`), `amount > 0`, `source_event_id`, `recorded_at`.
   - La suma de las asignaciones de un pago no puede pasar de `payment.amount`.
   - Solo se puede asignar a facturas **liberadas** (que existan en `office.invoice_release`).
   - Si una asignación deja el saldo de la factura por debajo de 0: rechazar, salvo `p_allow_overpayment=true` con razón. Se registra como sobrepago.
3. `finance.payment_void`: anula un pago o una asignación capturada por error (`target_kind`, `target_id`, `reason`, `source_event_id`). Las vistas ignoran lo anulado.

### Funciones
- `finance.record_payment(...) -> uuid | DUPLICATE`
- `finance.allocate(p_payment_id, p_invoice_id, p_amount, p_source_event_id, p_allow_overpayment default false, p_reason default null) -> text`
- `finance.record_check_for_invoice(p_invoice_id, p_amount, p_check_number, p_received_on, p_source_event_id, p_evidence_document_id default null)`: atajo para el caso habitual (un cheque, una factura). Crea el pago y la asignación en la misma transacción.
- `finance.void(...)`

### Estado calculado
- `finance.invoice_balance(p_invoice_id default null)` → `invoice_id, number, place, bill_to, issued_on, due_on, total, paid, balance, status, days_outstanding, days_overdue`.
  - `status`: `DRAFT` (sin liberar), `UNPAID`, `PARTIAL`, `PAID`, `OVERPAID`.
  - `days_outstanding` se cuenta desde `issued_on` hasta hoy (America/Chicago) o hasta el último pago si ya está `PAID`.
- `finance.receivables_aging()`: saldos abiertos agrupados por `bill_to` (owner/propiedad) en tramos de 0–15, 16–30, 31–60 y 60+ días, con el promedio de días hasta el pago de las facturas ya pagadas de ese mismo `bill_to`.
- Modificar `office.invoice_payload` para que `payments` se llene con las asignaciones vigentes (fecha, método, número de cheque, monto) y añada `balance_due`. **No cambiar ningún otro campo del payload**: el diseño de la factura depende de él.

### Pruebas (solo sintéticas)
1. Un cheque por una factura completa → `PAID`, saldo 0.
2. La misma captura del cheque repetida → `DUPLICATE`, sin un segundo pago.
3. Un pago parcial → `PARTIAL` con el saldo correcto.
4. Un cheque que cubre dos facturas → ambas en `PAID` y la suma cuadra.
5. Una asignación a una factura sin liberar → rechazada.
6. Una asignación mayor que el saldo sin override → rechazada; con override y razón → `OVERPAID`.
7. Anulación de un pago capturado por error → la factura vuelve a `UNPAID` y la historia se conserva.
8. Aging con dos `bill_to` distintos y antigüedades diferentes → tramos y promedios correctos.

---

## Parte B — `canonical_031_office_personal_cases`

### Contexto del dueño
Office también es la oficina administrativa personal: trámites personales, de negocio (LLC), legales, de gobierno y educativos. Hoy no hay trámites reales pendientes, así que se diseña y se prueba con casos hipotéticos.

Ya existen `cases`, `case_state`, `requirement`, `requirement_closure`, `deadline`, `milestone`, `document`, `document_version` y `case_document`. Faltan las siguientes piezas.

### Cambios
1. **Dónde vive el archivo original.** Los originales viven en Google Drive; Supabase guarda solo la referencia, el hash y los datos extraídos.
   - Nueva tabla `office.document_location`: `document_version_id`, `store` (`GDRIVE`, `SUPABASE_STORAGE`, `PHYSICAL`, `OTHER`), `locator` (ID o URL de Drive, ruta o "carpeta física X"), `source_event_id`, `recorded_at`. Puede haber varias ubicaciones por versión. Una ubicación nueva no borra la anterior.
   - Tabla `office.document_extract`: `document_version_id`, `fields jsonb` (por ejemplo número de póliza, fecha de vencimiento, monto), `extracted_by` (texto autodeclarado), `confirmed boolean default false`, `source_event_id`. Lo extraído por un agente queda sin confirmar hasta que el dueño lo confirme con otra fila.
2. **Ciclo de vida de los plazos.** Hoy un `deadline` se crea pero nunca se resuelve.
   - Tabla `office.deadline_outcome`: `deadline_id`, `outcome` (`MET`, `MISSED`, `MOVED`, `CANCELLED`), `new_due_at` (obligatorio si es `MOVED`), `note`, `source_event_id`. Si es `MOVED`, la función crea el plazo nuevo enlazado al anterior (`replaces_deadline_id`).
3. **Renovaciones recurrentes** (licencias, registro de vehículo, seguros, reportes anuales de la LLC).
   - Columnas o tabla `office.recurrence`: `case_id` o `deadline_id`, `every interval` (por ejemplo `1 year`), `lead_time interval` (cuánto antes avisar).
   - Al marcar como `MET` un plazo `RENEWAL` o `EXPIRATION` con recurrencia, se propone el siguiente plazo. Queda **propuesto, no creado**, hasta que el dueño lo confirme.
4. **Agenda.** `office.agenda(p_days integer default 30)` → plazos abiertos y requisitos sin cerrar de todos los casos `OPEN` o `WAITING`, ordenados por fecha, con `case_key`, `title`, `institution`, `kind`, `due_at`, `days_left` y `overdue boolean`. Incluye los avisos de renovación cuyo `lead_time` ya empezó. Es lo que un agente consulta para responder "¿qué tengo pendiente?".
5. **Resumen de un caso para un agente.** `office.case_brief(p_case_key)` → jsonb con estado actual, requisitos abiertos y cerrados, plazos con su desenlace, documentos con su versión vigente y ubicación, y los últimos 10 eventos del timeline. Debe servir para Progressive Retrieval: no carga los demás casos.

### Pruebas con casos hipotéticos (sintéticos)
1. **Renovación del registro de un vehículo (GOVERNMENT):** abrir el caso, plazo `EXPIRATION` con recurrencia anual y aviso 30 días antes, requisito `DOCUMENT` (inspección), documento con su ubicación en Drive. Marcar `MET` → se propone el plazo del año siguiente, sin crearlo.
2. **Reporte anual de la LLC (GOVERNMENT, institución: Texas Comptroller):** un plazo `FILING` movido una vez (`MOVED`) → el plazo nuevo queda enlazado y la historia conserva los dos.
3. **Disputa con un proveedor (LEGAL, `sensitive=true`):** requisitos `DECISION` y `DOCUMENT`, milestone `SUBMITTED` con una versión `SIGNED` y `RESOLVED` con `PARTIAL`. Comprobar que `agenda` no lo muestra una vez cerrado.
4. **Certificación técnica (CERTIFICATION, por ejemplo EPA 608):** un documento con datos extraídos por un agente sin confirmar y luego confirmados por el dueño. Ambas filas existen.
5. **Plazo vencido sin desenlace:** `agenda` lo marca `overdue=true`. Registrar `MISSED` → sale de la agenda.
6. **Reintentos:** repetir cualquier escritura con el mismo evento → `DUPLICATE` sin efecto doble.
7. **Frontera:** ningún dato de estos casos aparece en `invoice_payload` ni en las funciones de Work.

---

## Parte C — `canonical_032_office_invoice_corrections` (pendientes del piloto real del 2026-11-23)

Contexto: se emitió la primera factura real, INV-00101-606B Bracewood (`office.invoice` 270f4568-f73f-4cb4-9454-b2c175e3ae78), a nombre de Stephen Jones. Esa misma noche el dueño decidió facturar a **Clear River Real Estate Sales & Mgmt** (Identity 6b6efa84-…, que ya tiene dirección y correo). La decisión está capturada en el evento `chat:2026-11-24:inv-00101-rebill-clearriver`. Hoy Beta 4 no tiene forma de corregirlo.

1. **Anular y reemplazar una factura.** `office.void_invoice(p_invoice_id, p_reason, p_source_event_id)` y `office.reissue_invoice(p_invoice_id, cambios jsonb, p_source_event_id)`.
   - La factura original se conserva con estado `VOIDED` y razón.
   - La nueva factura **mantiene el mismo número** si la original nunca se envió (`invoice_release` sin envío externo). Si la original ya se envió, la nueva recibe un número nuevo.
   - Quitar la restricción de "una factura por trabajo" para las facturas anuladas: la regla pasa a ser una sola factura *vigente* por trabajo.
   - `invoice_payload` de una factura anulada debe indicarlo.
   - **Aplicarlo de inmediato a la INV-00101:** reemitir a `bill_to` Clear River con el evento anterior como fuente.
2. **Líneas de precio fijo.** Nuevo `kind='FLAT'` en `invoice_line`: monto fijo, sin minutos ni tarifa por hora. Una factura puede ser solo FLAT (trabajo sin horas) o mezclar FLAT, LABOR, MATERIALS y CHARGE. Si el trabajo no tiene horas confirmadas, `draft_invoice` acepta solo líneas FLAT más materiales y cargos.
3. **Tipos de relación nuevos en Identity.** `identity.propose_predicate(predicate, subject_kind, object_kind, meaning, source_event_id, proposed_by)` y su decisión, siguiendo el mismo patrón que `propose_entity` y `decide_proposal`. Si el dueño lo dijo explícitamente, el agente puede crearlo directo con un evento `owner_confirmation`. Si es una inferencia, queda propuesto. Primer caso: `vendor_for` (person|organization → organization), para Mark Jones → Clear River.
4. **Detalle del PDF.** `tools/office/invoice_pdf.py` imprime `Qty 6.5`, mientras que Invoicer imprime `6.50`. Formatear la cantidad con dos decimales para igualarlo. El PDF ya coincide en todo lo demás con el de Invoicer (comparado el 2026-11-23 con INV-00101).
5. **Destinatarios de envío.** Guardar a quién se envía cada factura (para, copia) con referencia a la regla `work/clearriver_invoice_email`. Por ahora solo se registra: el envío real sigue saliendo por Invoicer.

### Pruebas
- Anular y reemitir una factura sintética no enviada → el mismo número, la original `VOIDED` y la historia completa.
- Anular una factura ya enviada → la nueva lleva un número nuevo.
- Una factura FLAT sin horas → se acepta. Una factura LABOR sin horas → sigue rechazándose.
- Proponer un predicado sin confirmación → queda `OPEN`. Con `owner_confirmation` → se crea y la relación se puede usar.

## Entrega esperada
- Las tres migraciones en `sql/` siguiendo la numeración canónica, aplicadas en Supabase Beta 4.
- Pruebas sintéticas en CI PG17 (PASS/FAIL por escenario) y un archivo de evidencia en `docs/beta4/evidence/`.
- Una entrada en `docs/beta4/HISTORY.md` y una actualización de `OFFICE_DOMAIN.md`: Finance mínimo existe; Office cubre facturas y trámites personales.
- Lista explícita de lo que **no** se hizo: conexión real con Drive (solo se guarda el locator), lectura de cheques por OCR, recordatorios automáticos al teléfono.
