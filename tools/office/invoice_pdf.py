#!/usr/bin/env python3
"""Invoice PDF in the owner's existing layout (OFFICE_V1 §4, gate O3).

Reproduces, measured from a real invoice, the layout the client already
receives: Lato, letter, the property address as the title, green labels, the
same blocks and positions. Data comes as JSON (from office/work in the
database); this script holds no personal data.

usage: invoice_pdf.py invoice.json out.pdf
"""
import json
import os
import sys
from decimal import Decimal, ROUND_HALF_UP

from reportlab.lib.colors import HexColor, Color
from reportlab.lib.pagesizes import letter
from reportlab.lib.utils import simpleSplit
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

HERE = os.path.dirname(os.path.abspath(__file__))
pdfmetrics.registerFont(TTFont('Lato', os.path.join(HERE, 'fonts', 'Lato-Regular.ttf')))
pdfmetrics.registerFont(TTFont('Lato-Bold', os.path.join(HERE, 'fonts', 'Lato-Bold.ttf')))

W, H = letter
INK = HexColor('#323232')
GREEN = HexColor('#116001')
RULE_GREEN = Color(0.067, 0.376, 0.004)
GREY = Color(0.784, 0.784, 0.784)
LINK = HexColor('#3b82f6')
LEFT, RIGHT = 50, 562
ASC = 0.97           # measured on the reference invoice: layout top -> baseline, fraction of size
LEAD = 15.75         # line step for 11 pt
BOTTOM = 735         # last usable top before the footer


def money(v):
    v = Decimal(str(v)).quantize(Decimal('0.01'), ROUND_HALF_UP)
    s = '${:,.2f}'.format(abs(v))
    return '-' + s if v < 0 else s


def qty(v):
    # Two decimals, as Invoicer prints them (6.50, 1.00); compared 2026-11-23 on INV-00101.
    return '{:.2f}'.format(Decimal(str(v)).quantize(Decimal('0.01'), ROUND_HALF_UP))


class Doc:
    """Two passes: lay out into pages of draw ops, then draw with 'Page n of N'."""

    def __init__(self):
        self.pages = [[]]

    def op(self, *a):
        self.pages[-1].append(a)

    def text(self, x, top, s, font='Lato', size=11, color=INK, align='left', url=None):
        self.op('text', x, top, s, font, size, color, align, url)

    def rule(self, x1, x2, y, color, width):
        self.op('rule', x1, x2, y, color, width)

    def new_page(self):
        self.pages.append([('footer',)])

    def footer(self):
        self.op('footer')

    def save(self, path, title):
        c = canvas.Canvas(path, pagesize=letter)
        c.setTitle(title)
        n = len(self.pages)
        for i, ops in enumerate(self.pages, 1):
            for o in ops:
                if o[0] == 'footer':
                    self.text_footer(c, i, n)
                elif o[0] == 'text':
                    _, x, top, s, font, size, color, align, url = o
                    c.setFont(font, size)
                    c.setFillColor(color)
                    y = H - (top + ASC * size)
                    w = pdfmetrics.stringWidth(s, font, size)
                    if align == 'right':
                        x = x - w
                    elif align == 'center':
                        x = x - w / 2
                    c.drawString(x, y, s)
                    if url:
                        c.linkURL(url, (x, y - 3, x + w, y + size), relative=0)
                else:
                    _, x1, x2, y, color, width = o
                    c.setStrokeColor(color)
                    c.setLineWidth(width)
                    c.line(x1, H - y, x2, H - y)
            c.showPage()
        c.save()

    @staticmethod
    def text_footer(c, i, n):
        s = f'Page {i} of {n}'
        c.setFont('Lato', 11)
        c.setFillColor(INK)
        c.drawString(W / 2 - pdfmetrics.stringWidth(s, 'Lato', 11) / 2, H - (751 + ASC * 11), s)


def build(inv, out):
    d = Doc()
    # Header: the property as the title; the issuer at the right.
    d.text(LEFT, 57, inv['title'], 'Lato-Bold', 30)
    d.text(RIGHT, 48, inv['issuer']['name'], 'Lato-Bold', 13, align='right')
    for i, line in enumerate(inv['issuer']['lines']):
        d.text(RIGHT, 69 + 16 * i, line, align='right')
    # Content order follows the reference file too (text extraction order),
    # in case the client's system reads the PDF: footer, billed to, date,
    # number, reference, due date, balance; per line the amounts first.
    d.footer()
    # Billed to | dates, number, reference | due date, balance.
    d.text(LEFT, 169, 'Billed To', 'Lato-Bold', color=GREEN)
    for i, line in enumerate(inv['billed_to']):
        d.text(LEFT, 185 + LEAD * i, line)
    d.text(337, 169, 'Date Issued', 'Lato-Bold', color=GREEN)
    d.text(337, 185, inv['date_issued'])
    d.text(337, 216, 'Invoice Number', 'Lato-Bold', color=GREEN)
    d.text(337, 232, inv['number'])
    if inv.get('reference'):
        d.text(337, 264, 'Reference', 'Lato-Bold', color=GREEN)
        d.text(337, 280, inv['reference'])
    d.text(RIGHT, 169, 'Due Date', 'Lato-Bold', color=GREEN, align='right')
    d.text(RIGHT, 185, inv['due_date'], align='right')

    items = inv['items']
    subtotal = sum(Decimal(str(it['rate'])) * Decimal(str(it['qty'])) for it in items)
    payments = inv.get('payments', [])
    paid = sum(Decimal(str(p['amount'])) for p in payments)
    balance = subtotal - paid
    d.text(RIGHT, 296, 'Balance Due', 'Lato-Bold', color=GREEN, align='right')
    d.text(RIGHT, 311, money(balance), 'Lato-Bold', 15.9, align='right')

    # Items.
    def header(top):
        d.text(LEFT, top, 'Description', 'Lato-Bold', color=GREEN)
        d.text(408, top, 'Rate', 'Lato-Bold', color=GREEN, align='right')
        d.text(460, top, 'Qty', 'Lato-Bold', color=GREEN, align='right')
        d.text(RIGHT, top, 'Amount', 'Lato-Bold', color=GREEN, align='right')

    d.rule(LEFT, RIGHT, 350, RULE_GREEN, 2)
    header(362)
    top = 387.6
    for n, it in enumerate(items):
        desc = simpleSplit(it.get('description', ''), 'Lato', 11, 300) if it.get('description') else []
        height = LEAD * (len(desc) + 1)
        if top + height > BOTTOM:
            d.new_page()
            top = 60
            header(top)
            top += 25
        amount = Decimal(str(it['rate'])) * Decimal(str(it['qty']))
        d.text(408, top, money(it['rate']), align='right')
        d.text(460, top, qty(it['qty']), align='right')
        d.text(RIGHT, top, money(amount), align='right')
        d.text(LEFT, top, it['title'], 'Lato-Bold')
        for i, line in enumerate(desc):
            d.text(LEFT, top + 16 + LEAD * i, line)
        last = top + 16 + LEAD * (len(desc) - 1) if desc else top
        if n < len(items) - 1:
            d.rule(LEFT, RIGHT, last + 23.5, GREY, 0.5)
            top = last + 33.6
        else:
            d.rule(LEFT, RIGHT, last + 23.7, GREY, 0.5)
            top = last + 37.8

    # Totals.
    need = 32 + 19 * len(payments) + 42
    if top + need > BOTTOM:
        d.new_page()
        top = 60
    d.text(434, top, 'SubTotal', 'Lato-Bold', align='right')
    d.text(RIGHT, top, money(subtotal), 'Lato-Bold', align='right')
    d.rule(306, RIGHT, top + 22.9, GREY, 0.5)
    top += 31.6
    d.text(434, top, 'Total', 'Lato-Bold', align='right')
    d.text(RIGHT, top, money(subtotal), 'Lato-Bold', align='right')
    for p in payments:
        top += 19.1
        d.text(434, top, 'Payment ' + p['date'], 'Lato-Bold', align='right')
        d.text(RIGHT, top, money(-Decimal(str(p['amount']))), 'Lato-Bold', align='right')
    d.rule(306, RIGHT, top + 23.2, RULE_GREEN, 2)
    top += 33.1
    d.text(434, top, 'Balance Due', align='right')
    d.text(RIGHT, top, money(balance), align='right')
    top += 40

    # Notes and attachments flow after the totals, on a new page if needed.
    notes = inv.get('notes', [])
    atts = inv.get('attachments', [])
    blocks = []
    if notes:
        lines = []
        for k, para in enumerate(notes):
            if k:
                lines.append('')
            lines += simpleSplit(para, 'Lato', 11, RIGHT - LEFT)
        blocks.append(('Notes', [(l, None) for l in lines]))
    if atts:
        blocks.append(('Attachments', [(a['name'], a.get('url')) for a in atts]))
    for label, lines in blocks:
        need = 16 + LEAD * len(lines)
        if top + need > BOTTOM:
            d.new_page()
            top = 60
        d.text(LEFT, top, label, color=GREEN)
        for i, (line, url) in enumerate(lines):
            if line:
                d.text(LEFT, top + 16 + LEAD * i, line, color=LINK if url else INK, url=url)
        top += 16 + LEAD * len(lines) + 12

    d.save(out, f"Invoice {inv['number']}")
    return {'subtotal': str(subtotal), 'paid': str(paid), 'balance': str(balance), 'pages': len(d.pages)}


if __name__ == '__main__':
    with open(sys.argv[1]) as f:
        print(json.dumps(build(json.load(f), sys.argv[2])))
