"""Tests for tools/office: invoice PDF and invoice email (gates O3, O9, O10).

Fictional data only. Run from the repository root:

    python3 -m unittest discover -s tests/office_tools -v

Optional parity check with the database: set ARIEL_INVOICE_PAYLOADS to a JSON
file holding [{"payload": office.invoice_payload(id),
"db": office.invoice_email_body(payload)}, ...]. Each email from
invoice_email.py must then be identical to the one the database builds.
CI dumps that file from the clean build (fictional invoices of the O-tests).
"""
import copy
import json
import os
import subprocess
import sys
import tempfile
import unittest
from decimal import Decimal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TOOLS = os.path.join(ROOT, 'tools', 'office')
sys.path.insert(0, TOOLS)

import invoice_email  # noqa: E402
import invoice_pdf  # noqa: E402
import verify_invoice_draft  # noqa: E402
from email.message import EmailMessage  # noqa: E402

from pypdf import PdfReader  # noqa: E402

with open(os.path.join(TOOLS, 'example_invoice.json')) as f:
    EXAMPLE = json.load(f)


def pdf_text(path):
    return [page.extract_text() for page in PdfReader(path).pages]


class Formatting(unittest.TestCase):
    def test_money_rounds_half_up_with_thousands(self):
        for fn in (invoice_pdf.money, invoice_email.money):
            self.assertEqual(fn(1234.5), '$1,234.50')
            self.assertEqual(fn('0.005'), '$0.01')
            self.assertEqual(fn(-50), '-$50.00')
            self.assertEqual(fn(0), '$0.00')

    def test_qty_two_decimals(self):
        for fn in (invoice_pdf.qty, invoice_email.qty):
            self.assertEqual(fn(6.5), '6.50')
            self.assertEqual(fn(1), '1.00')
            self.assertEqual(fn('2.345'), '2.35')


class Pdf(unittest.TestCase):
    def build(self, inv):
        out = os.path.join(self.tmp.name, 'out.pdf')
        result = invoice_pdf.build(inv, out)
        return result, out

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def test_example_totals_and_text(self):
        result, out = self.build(EXAMPLE)
        self.assertEqual(Decimal(result['subtotal']), Decimal('150.90'))  # 45 x 2.5 + 38.40
        self.assertEqual(Decimal(result['balance']), Decimal('150.90'))
        self.assertEqual(result['pages'], 1)
        text = pdf_text(out)[0]
        for s in ('100 FICTIONAL LN', 'Billed To', 'Invoice Number', 'INV-00100-100 Fictional Ln',
                  'Kitchen sink leak', 'Balance Due', '$150.90', '$112.50', '2.50', 'Page 1 of 1',
                  'Attachments', 'receipt_hardware_store.jpg'):
            self.assertIn(s, text)

    def test_partial_payment_lowers_balance(self):
        inv = copy.deepcopy(EXAMPLE)
        inv['payments'] = [{'date': 'December 5, 2026', 'amount': 50}]
        result, out = self.build(inv)
        self.assertEqual(Decimal(result['balance']), Decimal('100.90'))
        text = pdf_text(out)[0]
        self.assertIn('Payment December 5, 2026', text)
        self.assertIn('-$50.00', text)
        self.assertIn('$100.90', text)

    def test_waived_invoice_without_lines(self):
        # O10: every charge rejected -> items [] and total 0 must still draw.
        inv = copy.deepcopy(EXAMPLE)
        inv['items'] = []
        result, out = self.build(inv)
        self.assertEqual(Decimal(result['subtotal']), 0)
        self.assertIn('$0.00', pdf_text(out)[0])

    def test_zero_flat_line(self):
        inv = copy.deepcopy(EXAMPLE)
        inv['items'] = [{'title': 'Service call (no charge)', 'rate': 0, 'qty': 1}]
        result, out = self.build(inv)
        self.assertEqual(Decimal(result['balance']), 0)
        self.assertIn('Service call (no charge)', pdf_text(out)[0])

    def test_many_lines_paginate_with_footer(self):
        inv = copy.deepcopy(EXAMPLE)
        line = {'title': 'Fictional line', 'description': 'Fictional description ' * 12, 'rate': 10, 'qty': 1}
        inv['items'] = [dict(line) for _ in range(25)]
        result, out = self.build(inv)
        self.assertGreater(result['pages'], 1)
        self.assertEqual(Decimal(result['subtotal']), Decimal('250.00'))
        pages = pdf_text(out)
        self.assertEqual(len(pages), result['pages'])
        n = len(pages)
        for i, text in enumerate(pages, 1):
            self.assertIn(f'Page {i} of {n}', text)
        self.assertIn('Description', pages[1])  # header repeats on the next page

    def test_cli(self):
        out = os.path.join(self.tmp.name, 'cli.pdf')
        r = subprocess.run([sys.executable, os.path.join(TOOLS, 'invoice_pdf.py'),
                            os.path.join(TOOLS, 'example_invoice.json'), out],
                           capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(r.stdout)['pages'], 1)
        with open(out, 'rb') as f:
            self.assertEqual(f.read(5), b'%PDF-')


def payload(**over):
    p = {
        'title': '100 FICTIONAL LN', 'number': 'INV-00100-100 Fictional Ln',
        'issuer': {'name': 'Fictional Contractor',
                   'lines': ['1 Example St', 'Austin, Texas, 78701, United States', '5550000000',
                             'contractor@example.test']},
        'billed_to': ['Fictional Manager', '2 Example Rd'],
        'date_issued': 'December 1, 2026', 'due_date': 'December 31, 2026',
        'items': [{'title': 'Labor', 'description': 'Fictional work', 'rate': 45, 'qty': 2}],
        'payments': [], 'notes': ['Fictional note.'], 'total': 90, 'balance_due': 90,
    }
    p.update(over)
    return p


class Email(unittest.TestCase):
    def label(self, p):
        return invoice_email.status_of(p)[0]

    def test_subject(self):
        subject, _, text = invoice_email.build(payload())
        self.assertEqual(subject, 'Invoice INV-00100-100 Fictional Ln from Fictional Contractor')
        self.assertTrue(text.startswith(subject))

    def test_statuses(self):
        self.assertEqual(self.label(payload()), 'UNPAID')
        self.assertEqual(self.label(payload(balance_due=40)), 'PARTIALLY PAID')
        self.assertEqual(self.label(payload(balance_due=0)), 'PAID')
        self.assertEqual(self.label(payload(total=0, balance_due=0, items=[])), 'NO CHARGE')
        self.assertEqual(self.label(payload(voided=True)), 'VOID')
        self.assertEqual(self.label(payload(voided=True, total=0, balance_due=0)), 'VOID')

    def test_contact_and_amounts(self):
        _, html_body, text = invoice_email.build(payload(
            payments=[{'date': 'December 5, 2026', 'amount': 50, 'check_number': '1042'}], balance_due=40))
        self.assertIn('Balance Due: $40.00', text)
        self.assertIn('Total: $90.00', text)
        self.assertIn('5550000000', text)
        self.assertIn('contractor@example.test', text)
        self.assertIn('Payment December 5, 2026 (check #1042)', html_body)
        self.assertIn('2.00 × $45.00', html_body)
        self.assertNotIn('Pay Now', html_body)

    def test_both_bodies_contain_every_detail(self):
        p = payload(items=[
            {'title': 'Labor', 'description': 'Repair <fixture> & test', 'rate': 45, 'qty': 3},
            {'title': 'Materials', 'description': 'Fictional gasket', 'rate': 12.34, 'qty': 1}],
            payments=[{'date': 'December 5, 2026', 'amount': 50, 'check_number': '1042'}],
            notes=['Fictional warranty.'], total=147.34, balance_due=97.34)
        _, body, text = invoice_email.build(p)
        for marker in ('Labor', 'Materials', '3.00 × $45.00', '$135.00', '1.00 × $12.34',
                       'Fictional gasket', 'Payment December 5, 2026 (check #1042)',
                       '-$50.00', 'Fictional warranty.', '$97.34'):
            self.assertIn(marker, body)
            self.assertIn(marker, text)
        self.assertIn('Repair &lt;fixture&gt; &amp; test', body)
        self.assertIn('Repair <fixture> & test', text)

    def test_text_waived_no_lines(self):
        _, body, text = invoice_email.build(payload(items=[], total=0, balance_due=0))
        for s in ('Invoice Details', 'NO CHARGE', '$0.00', 'Fictional note.'):
            self.assertIn(s, body)
            self.assertIn(s, text)

    def test_saved_mime_must_match_current_bundle(self):
        subject, body, text = invoice_email.build(payload())
        bundle = {'ready': True, 'bundle_sha256': 'fictional-snapshot', 'subject': subject,
                  'to': ['fictional@example.test'], 'cc': ['copy@example.test'],
                  'html': body, 'text': text, 'pdf_filename': 'invoice.pdf'}
        attachments = {'invoice.pdf': b'%PDF-fictional', 'receipt.jpg': b'fictional receipt'}
        def raw(html_body=body, plain=text, files=attachments, to='fictional@example.test'):
            msg = EmailMessage()
            msg['Subject'], msg['To'], msg['Cc'] = subject, to, 'copy@example.test'
            msg.set_content(plain)
            msg.add_alternative(html_body, subtype='html')
            for name, content in files.items():
                msg.add_attachment(content, maintype='application', subtype='octet-stream', filename=name)
            return msg.as_bytes()
        verify = verify_invoice_draft.verify
        self.assertEqual(verify(bundle, bundle, raw(), attachments), [])
        self.assertIn('text body mismatch', verify(bundle, bundle, raw(plain='Total only'), attachments))
        self.assertIn('html body mismatch', verify(bundle, bundle, raw(html_body='<p>Total only</p>'), attachments))
        self.assertIn('attachment names or bytes mismatch',
                      verify(bundle, bundle, raw(files={'invoice.pdf': b'%PDF-older'}), attachments))
        self.assertIn('invoice bundle changed or missing',
                      verify(bundle, dict(bundle, bundle_sha256='later'), raw(), attachments))
        self.assertIn('to mismatch', verify(bundle, bundle, raw(to='other@example.test'), attachments))

    def test_escapes_html(self):
        _, html_body, _ = invoice_email.build(payload(title='<b>Fictional & Co</b>'))
        self.assertIn('&lt;b&gt;Fictional &amp; Co&lt;/b&gt;', html_body)
        self.assertNotIn('<b>Fictional', html_body)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as d:
            src = os.path.join(d, 'p.json')
            with open(src, 'w') as f:
                json.dump(payload(), f)
            r = subprocess.run([sys.executable, os.path.join(TOOLS, 'invoice_email.py'), src, os.path.join(d, 'out')],
                               capture_output=True, text=True, check=True)
            self.assertIn('Invoice INV-00100', json.loads(r.stdout)['subject'])
            for name in ('email.html', 'email.txt'):
                self.assertTrue(os.path.getsize(os.path.join(d, 'out', name)) > 0)


@unittest.skipUnless(os.environ.get('ARIEL_INVOICE_PAYLOADS'), 'set ARIEL_INVOICE_PAYLOADS for the database parity check')
class DatabaseParity(unittest.TestCase):
    def test_email_identical_to_database(self):
        with open(os.environ['ARIEL_INVOICE_PAYLOADS']) as f:
            rows = json.load(f)
        self.assertGreater(len(rows), 0)
        labels = set()
        for r in rows:
            subject, html_body, text = invoice_email.build(r['payload'])
            with self.subTest(number=r['payload'].get('number')):
                self.assertEqual(subject, r['db']['subject'])
                self.assertEqual(text, r['db']['text'])
                self.assertEqual(html_body, r['db']['html'])
            labels.add(invoice_email.status_of(r['payload'])[0])
        self.assertIn('NO CHARGE', labels)  # the O10 fixture is in the set

    def test_every_payload_draws(self):
        with open(os.environ['ARIEL_INVOICE_PAYLOADS']) as f:
            rows = json.load(f)
        with tempfile.TemporaryDirectory() as d:
            for i, r in enumerate(rows):
                with self.subTest(number=r['payload'].get('number')):
                    result = invoice_pdf.build(r['payload'], os.path.join(d, f'{i}.pdf'))
                    self.assertEqual(Decimal(result['subtotal']).quantize(Decimal('0.01')),
                                     Decimal(str(r['payload']['total'] or 0)).quantize(Decimal('0.01')))


if __name__ == '__main__':
    unittest.main()
