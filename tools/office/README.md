# Office tools

`invoice_pdf.py` turns an invoice's JSON into a PDF with the layout the main client already receives. Gate O3 (OFFICE_V1 §4).

Measured against a real invoice (that invoice is not in Git):
- 58 of 58 text spans: baseline within 0.6 pt, x within 0.4 pt;
- rules within 1 pt;
- `pdftotext -layout` output identical;
- `pdftotext -raw` output identical, so the text comes out in the same order if the client's system reads the PDF.

The script holds no personal data: the issuer, the billed-to block and the lines come from the JSON. `example_invoice.json` is fictional. The fonts are Lato (SIL Open Font License, `fonts/OFL.txt`).

    python3 tools/office/invoice_pdf.py tools/office/example_invoice.json out.pdf
