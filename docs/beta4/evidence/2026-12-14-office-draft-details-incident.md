# INCIDENT — Office: borrador de factura sin detalle en el correo

**Fecha:** 2026-12-14 (CST). **Estado:** incidente operativo corregido en los borradores afectados; prevención y causa interna exacta pendientes de revisión. **Alcance:** Office, interfaz Gmail. No constituye cambio de política de cobro, ni gate nuevo.

## Hechos verificados

- El propietario reportó que dos borradores recientes no contenían el detalle de la factura como los anteriores.
- En Gmail, ambos borradores conservaban encabezado, saldo, destinatarios y PDF adjunto; les faltaban la sección `Invoice Details`, las líneas (títulos, descripciones, cantidades, tarifas y subtotales) y las notas en **ambas** alternativas MIME (HTML y texto plano).
- Se comparó con dos correos anteriores enviados que sí contenían el detalle. No era un simple problema de renderizado del cliente: el contenido estaba ausente de los cuerpos almacenados.
- En Git, `tools/office/invoice_email.py` incluye incondicionalmente la sección HTML `Invoice Details`, itera `items`, incluye pagos y notas. El contrato vivo `office.invoices` dice que el flujo normal consume `office.invoice_email(invoice)` para el asunto, destinatarios y cuerpos; `sql/035_office_prices_and_invoice_email.sql` usa `office.invoice_payload` y `office.invoice_email_body`.
- **Hipótesis, no causa confirmada:** los borradores se crearon por una ruta que produjo una plantilla abreviada en lugar de consumir el HTML canónico sin cambios. No se recuperó el rastro de ejecución original; no se atribuye el defecto a un agente concreto, a Gmail ni a una migración sin evidencia.
- **Defecto independiente observado en el código:** el renderer Python construye el HTML completo, mientras su alternativa `text` no itera líneas, pagos ni notas. No explica que el HTML también faltara en los dos borradores. La paridad SQL/Python, por sí sola, no demuestra completitud semántica de ambas alternativas.

## Corrección operativa verificada

- Se leyeron los dos PDFs originales adjuntos y el recibo original, sin alterar sus bytes. El contenido exacto de esos PDFs fue la fuente de los títulos, descripciones, cantidades, importes y notas. El conector no permitió leer `office.invoice_status` por número (relación no nombrada por un contrato), por lo que **no** se afirmó haber recuperado el payload vivo ni se usó SQL libre.
- Se reconstruyó el HTML con el renderer de Git y se completó la alternativa de texto desde los mismos datos; se actualizó el cuerpo de los **mismos dos borradores**, sin cambiar destinatarios, asuntos, importes ni adjuntos. Se ajustó la nota de adjuntos del correo que incluye un recibo.
- **PASS**: se comprobó que la suma de líneas coincide con el total de cada PDF; se releyeron ambos borradores desde Gmail. Ambas alternativas MIME coinciden con los cuerpos preparados, contienen todas las líneas y notas; ambos mensajes siguen en estado `DRAFT`.
- **PASS**: se descargaron nuevamente los dos PDF y el recibo después de la actualización y se compararon byte por byte con sus originales. Los tres son idénticos. Los destinatarios y asuntos coinciden con los anteriores.
- No se enviaron correos, ni se alteraron facturas, estados de Office, saldos o datos en Supabase; Beta 3 no se tocó. No se publican contenidos de facturas, ubicaciones, importes, identificadores Gmail, hashes de adjuntos ni otros datos operativos privados en Git.

## Prevención propuesta (pendiente de autorización/implementación)

1. Usar el contrato de Office como única autoridad de contenidos: `office.invoice_email(invoice)` para el asunto, destinatarios y cuerpos, `office.invoice_payload(invoice)` para el PDF. No sustituir el cuerpo HTML completo por una versión resumida ni reconstruir cargos desde la memoria. Si no se consigue la fuente canónica, detener la generación y señalar el bloqueo.
2. Antes de considerar preparado un borrador nuevo, verificar explícitamente que cada línea, descripción, cantidad, tarifa, subtotal, nota y pago del payload aparezca en HTML y texto plano; comprobar sumas, balance, destinatarios autorizados y adjuntos. Después de guardar, releer el borrador real de Gmail, sin enviarlo automáticamente.
3. Proponer una regresión con fixture sintético de varias líneas, material, notas, pago y cargo de cero, que falle si se omite un componente en HTML o texto plano. Corregir en conjunto el renderer SQL y Python si corresponde, preservando su paridad y la cadena canónica. No se modifican esos renderers en este PR documental.
4. Revisar el mecanismo de recuperación del UUID por número de factura desde el conector, con contrato explícito si resulta necesario, y recuperar la traza de generación original si existe. No ampliar permisos ni declarar resuelta la causa raíz sin esa evidencia.

**Criterio de cierre futuro:** las facturas de prueba y los borradores reales pertinentes demuestran igualdad semántica entre payload, PDF y ambos cuerpos; los borradores incompletos no pueden pasar la verificación. El envío continúa siendo decisión explícita del propietario.
