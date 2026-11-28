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
- El correo que usa el flujo real lo arma la base (`office.invoice_email_body`, 035 y 040); este script es su referencia y debe dar el mismo resultado byte a byte. Una factura de $0 dice «NO CHARGE» (O10).

## Pruebas

    python3 -m unittest discover -s tests/office_tools -v

Necesita `reportlab` y `pypdf`. Con `ARIEL_INVOICE_PAYLOADS=<archivo>` compara además el correo de este script con el de la base, factura por factura, y dibuja el PDF de cada una (el CI genera ese archivo con las facturas ficticias de la cadena limpia).
