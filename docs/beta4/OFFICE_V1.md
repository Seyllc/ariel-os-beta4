# OFFICE V1 — Expedientes y documentos

**Estado: [PROPOSED]**, 2026-11-21. Redactado por Claude Opus 5.5.

Fuentes:
- una visión general de ChatGPT que compartió el propietario;
- la corrección de esa visión discutida en la conversación;
- el patrón de archivo en Drive de Beta 3, leído en solo lectura.

Es un diseño: no contiene migraciones ni autoriza aplicar nada. Lo que no esté marcado como decisión del propietario es propuesta.

## 1. Qué es Office

Office es tu oficina administrativa personal dentro de Ariel OS. No es la oficina de una compañía cliente. Se encarga de todo el papeleo de tu vida: personal, de negocio, legal, de gobierno, profesional y educativo. Eso incluye documentos, formularios, expedientes, requisitos, versiones, evidencias de presentación, plazos y renovaciones.

**Office es dueño del proceso documental, no de los hechos que describen los documentos:**
- Work sigue siendo dueño de las horas.
- Health sigue siendo dueño de lo médico.
- Finance sigue siendo dueño del dinero.

Office prepara una factura desde las horas de Work, pero no las cambia. Tampoco da por resuelto un trámite porque se preparó o se presentó un formulario.

## 2. Núcleo: expediente + documento

| Entidad | Qué es | Paralelo en Work |
|---|---|---|
| **Expediente** (`office.case`) | Un propósito administrativo: qué se busca, ante qué institución, qué se ha hecho y qué falta. | `work.job` |
| **Documento** (`office.document`) | Una pieza: tipo, origen y estado. Puede respaldar varios expedientes sin duplicarse. | — |
| **Versión** (`office.document_version`) | Contenido fijado: número, huella (hash), archivo en Drive y estado (borrador, aprobado, firmado, presentado). | — |
| **Requisito / pendiente** | Lo que falta: verificar, decidir o conseguir. | `VERIFY` / `DECISION` / `RESOURCE` (W3b) |
| **Plazo** | Fecha de presentación, audiencia, vencimiento o renovación. | Visitas y calendario (W4) |
| **Evidencia** | Prueba de un acontecimiento. | Captura con procedencia |

**Tres acontecimientos distintos con evidencia distinta.** Es el mismo patrón que «estado interno ≠ estado externo» de W3:
- **preparado:** existe una versión;
- **presentado:** hay un comprobante de envío o presentación;
- **resuelto:** hay una respuesta oficial.

## 3. Archivos: Drive como almacén, la base como registro

[VERIFIED — Beta 3, solo lectura] Beta 3 guarda en la base las versiones de documento, en `admin.document_versions` (versión, estado, `content_hash`). El archivo vive en Google Drive y se registra así:
- `system_b2.evidence_ingestion_outbox`: cola de lo que hay que archivar;
- `system_b2.durable_evidence_registry`: proveedor, `provider_file_id`, tipo de archivo, procedencia y `source_fingerprint`.

[PROPOSED] Beta 4 reescribe ese patrón desde cero, sin portar código (P-E2E-04):
- La base guarda la versión, la huella, el ID del archivo en Drive y la procedencia. **Nunca el archivo.**
- Una cola de archivado, como la del calendario en W4, le dice al agente qué subir a Drive. El agente sube el archivo y deja un recibo con el ID.
- Esa misma cola sirve después para las fotos de diagnóstico de Work.
- **El agente edita los archivos** (Word, PDF); Ariel OS no es un editor. Guarda qué versión existe, dónde está, qué la produjo y qué estado tiene.
- Un formulario oficial no siempre puede llenarse solo de forma fiable: el agente marca cuándo necesita revisión humana.

## 4. Primer expediente real: una factura

[PROPOSED] El núcleo es el expediente y el documento, no la factura. Aun así, el primer caso real conviene que sea una factura:
- es frecuente y de bajo riesgo;
- **lee las horas de Work sin apropiarse de ellas**. Es la primera prueba de un dominio consultando a otro: lo que hace falta para diseñar la capa transversal (X-01) con datos y no en abstracto.

[DECIDED — OWNER, 2026-11-21] Casi todas las facturas van a la compañía cliente principal. Desde que aumentó el flujo de trabajo, se cobra **por horas**; antes era por proyecto. Hoy se emiten en un servicio de pago (invoicer.ai), y el propietario quiere reproducir el mismo diseño para no romper la continuidad con el cliente y dejar de pagar ese servicio.

[VERIFIED — factura real y correo, solo lectura]
- Una factura por propiedad. El título es la dirección y el número es consecutivo más la dirección: `INV-000NN-<dirección>`.
- Líneas con título y descripción, tarifa y cantidad; los materiales van en una línea aparte.
- Notas, y adjuntos como enlaces.
- El cliente pidió corregir la dirección de una factura y pidió los recibos de materiales con cada factura.

[PROPOSED] El cliente parece llenar su sistema con lo que viene en el PDF, pero no está verificado. Por eso el generador (`tools/office/invoice_pdf.py`) reproduce la posición **y el orden del texto** del PDF de referencia: `pdftotext -layout` y `-raw` dan resultados idénticos.

Pendientes de esta parte:
- correo de envío (hoy sale de invoicer.ai);
- tarifas por tipo de trabajo;
- enlaces de adjuntos (hoy apuntan a invoicer.ai; con O2 apuntarían a Drive).

## 5. Sensibilidad

[PROPOSED] Las partes legal y gubernamental (un divorcio, documentos de identidad, trámites) son sensibles. Esos expedientes se registran como área `SENSITIVE`: se listan sin abrir, igual que Health.

Office nunca guarda números de identificación oficiales en texto plano. Esos números no salen del archivo en Drive.

## 6. Gates propuestos

| Gate | Entrega | Aceptación (ficticia) |
|---|---|---|
| **O1 — Expediente y documento** | `office.case`, `office.document`, versiones con huella, estados preparado / presentado / resuelto, requisitos y plazos, en `index('office')` y `browse` | Un expediente ficticio con 3 documentos y 2 versiones. Presentado ≠ resuelto. Un requisito pendiente bloquea el cierre. |
| **O2 — Archivo en Drive** | Cola de archivado + recibo con ID de Drive; idempotente, como el calendario | Una versión genera una tarea; el recibo DONE se registra una vez; un replay no duplica. |
| **O3 — Factura desde Work** | Expediente de facturación que lee `work.job_hours` / `company_hours` y declara `work.hours → office` en `area_effect` | Las horas de la factura coinciden con Work; Work no cambia; las horas sin confirmar no entran. |
| **O4 — Certificaciones y trámites** | Vigencias y renovaciones como plazos; expedientes sensibles | Una certificación por vencer aparece en la bandeja; un expediente sensible se lista sin abrirse. |

## 7. Preguntas abiertas

1. ¿Qué factura sería la primera? ¿A qué compañía, con tarifa fija o por hora, y cada cuánto?
2. ¿Quién emite hoy tus facturas (plantilla de Word, una app) y en qué carpeta de Drive viven?
3. ¿Qué otros expedientes tienes vivos hoy y cuál urge más: certificación, vehículo, legal?
4. ¿Office necesita contactos de instituciones (juzgado, agencia), o basta con el nombre en el expediente?
