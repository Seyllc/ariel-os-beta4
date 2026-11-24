# Office tools

`invoice_pdf.py` turns an invoice's JSON into a PDF with the layout the main client already receives. Gate O3 (OFFICE_V1 §4).

Measured against a real invoice (that invoice is not in Git):
- 58 of 58 text spans: baseline within 0.6 pt, x within 0.4 pt;
- rules within 1 pt;
- `pdftotext -layout` output identical;
- `pdftotext -raw` output identical, so the text comes out in the same order if the client's system reads the PDF.

The script holds no personal data: the issuer, the billed-to block and the lines come from the JSON. `example_invoice.json` is fictional. The fonts are Lato (SIL Open Font License, `fonts/OFL.txt`).

    python3 tools/office/invoice_pdf.py tools/office/example_invoice.json out.pdf

## Correo de factura (`invoice_email.py`)

`python3 tools/office/invoice_email.py payload.json salida/` toma el JSON de `office.invoice_payload(factura)` y escribe `email.html` (el diseño de la página de factura de Invoicer: estado, lugar, emisor, Balance Due, tabla de datos, detalle, contacto) y `email.txt`. Imprime el asunto, con el formato de Invoicer: `Invoice <número> from <emisor>`.

- Va desde el Gmail del propietario como borrador, con el PDF de `invoice_pdf.py` adjunto; destinatarios según `office.invoice_recipient_current`.
- No hay "Pay Now" ni enlaces "View/Download": Beta 4 no cobra con tarjeta y el PDF va adjunto.
- Enviar es decisión del propietario.
