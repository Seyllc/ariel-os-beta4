#!/usr/bin/env python3
"""Invoice email in the client's familiar layout (like the Invoicer client page).

Input: the JSON of office.invoice_payload(invoice). Output: subject, HTML body
and plain-text body, ready for a Gmail draft with the PDF from invoice_pdf.py
attached.

  python3 tools/office/invoice_email.py payload.json out_dir/

Writes out_dir/email.html, out_dir/email.txt and prints {"subject": ...}.
No online payment: Beta 4 does not take cards, so there is no "Pay Now";
the PDF is attached instead of "View/Download Invoice" links.
"""
import html
import json
import os
import sys
from decimal import Decimal, ROUND_HALF_UP


def money(v):
    d = Decimal(str(v or 0)).quantize(Decimal('0.01'), ROUND_HALF_UP)
    return '-${:,.2f}'.format(-d) if d < 0 else '${:,.2f}'.format(d)


def qty(v):
    return '{:.2f}'.format(Decimal(str(v)).quantize(Decimal('0.01'), ROUND_HALF_UP))


def status_of(p):
    if p.get('voided'):
        return 'VOID', '#fee2e2', '#991b1b'
    total = Decimal(str(p.get('total') or 0))
    due = Decimal(str(p.get('balance_due') if p.get('balance_due') is not None else total))
    # Waived work (O10, sql/040): a total of 0 is not a payment.
    if total <= 0:
        return 'NO CHARGE', '#f3f4f6', '#374151'
    if due <= 0:
        return 'PAID', '#d1fae5', '#065f46'
    if due < total:
        return 'PARTIALLY PAID', '#fef3c7', '#92400e'
    return 'UNPAID', '#dbeafe', '#1e40af'


def build(p):
    e = html.escape
    issuer = p['issuer']['name']
    lines = p['issuer'].get('lines', [])
    phone = next((l for l in lines if l.replace('-', '').replace(' ', '').isdigit()), '')
    email = next((l for l in lines if '@' in l), '')
    address = ', '.join(l for l in lines if l not in (phone, email))
    label, band_bg, band_fg = status_of(p)
    total = p.get('total') or 0
    balance = p.get('balance_due') if p.get('balance_due') is not None else total
    billed = p.get('billed_to') or ['']
    subject = 'Invoice {} from {}'.format(p['number'], issuer)

    font = "font-family:Helvetica,Arial,sans-serif;"
    row = ('<tr><td style="{f}padding:10px 0;color:#4b5563;font-size:15px;border-bottom:1px solid #f3f4f6;white-space:nowrap;padding-right:12px;'
           'vertical-align:top">{k}</td><td style="{f}padding:10px 0;color:#111827;font-size:15px;'
           'border-bottom:1px solid #f3f4f6;text-align:right;{w}">{v}</td></tr>')
    details = ''.join(row.format(f=font, k=k, v=v, w=w) for k, v, w in [
        ('Invoice #', e(p['number']), 'font-weight:bold'),
        ('Billed To', e(billed[0]), 'font-weight:bold'),
        ('Date Issued', e(p.get('date_issued', '')), ''),
        ('Due Date', e(p.get('due_date', '')), ''),
        ('Total', money(total), ''),
        ('Balance', money(balance), 'font-weight:bold'),
    ])
    items = ''
    for it in p.get('items') or []:
        amount = Decimal(str(it['rate'])) * Decimal(str(it['qty']))
        desc = ('<div style="color:#6b7280;font-size:13px;margin-top:2px">{}</div>'.format(e(it['description']))
                if it.get('description') else '')
        items += ('<tr><td style="{f}padding:8px 0;font-size:14px;color:#111827;border-bottom:1px solid #f3f4f6">{t}{d}</td>'
                  '<td style="{f}padding:8px 0;font-size:14px;color:#374151;text-align:right;white-space:nowrap;'
                  'border-bottom:1px solid #f3f4f6">{q} × {r}</td>'
                  '<td style="{f}padding:8px 0 8px 12px;font-size:14px;color:#111827;text-align:right;'
                  'border-bottom:1px solid #f3f4f6">{a}</td></tr>').format(
            f=font, t=e(it['title']), d=desc, q=qty(it['qty']), r=money(it['rate']), a=money(amount))
    pays = ''
    for pay in p.get('payments') or []:
        what = 'Payment {}'.format(pay.get('date', ''))
        if pay.get('check_number'):
            what += ' (check #{})'.format(pay['check_number'])
        pays += ('<tr><td colspan="2" style="{f}padding:6px 0;font-size:14px;color:#374151">{w}</td>'
                 '<td style="{f}padding:6px 0;font-size:14px;color:#374151;text-align:right">-{a}</td></tr>').format(
            f=font, w=e(what), a=money(pay['amount']))
    notes = ''.join('<p style="{f}margin:0 0 4px;font-size:13px;color:#6b7280">{n}</p>'.format(f=font, n=e(n))
                    for n in p.get('notes') or [])
    contact = ''.join(
        '<p style="{f}margin:6px 0;font-size:15px;color:#2563eb">{v}</p>'.format(f=font, v=e(v))
        for v in (phone, address) if v)

    body = f"""<!doctype html><html><body style="margin:0;padding:0;background:#f3f4f6">
<span style="display:none;font-size:1px;line-height:1px;max-height:0;max-width:0;opacity:0;overflow:hidden">{e(subject)} for {money(balance)}</span>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f3f4f6;padding:24px 0"><tr><td align="center">
<table role="presentation" width="600" cellpadding="0" cellspacing="0" style="width:100%;max-width:600px;background:#ffffff;border:1px solid #e5e7eb;border-radius:8px;overflow:hidden">
<tr><td style="{font}background:{band_bg};color:{band_fg};text-align:center;padding:12px;font-size:15px;letter-spacing:1px">{label}</td></tr>
<tr><td style="padding:28px 24px 8px;text-align:center">
  <h1 style="{font}margin:0;font-size:34px;color:#1f2937;font-weight:bold">{e(p.get('title', ''))}</h1>
  <p style="{font}margin:18px 0 0;font-size:22px;color:#1f2937">{e(issuer)}</p>
</td></tr>
<tr><td align="center" style="padding:20px 24px 8px">
  <table role="presentation" cellpadding="0" cellspacing="0" style="background:#eff6ff;border-radius:8px;width:100%;max-width:320px">
  <tr><td style="{font}text-align:center;padding:16px 12px 4px;font-size:14px;color:#1e40af;letter-spacing:1px">BALANCE DUE</td></tr>
  <tr><td style="{font}text-align:center;padding:0 12px 16px;font-size:36px;font-weight:bold;color:#1e3a8a">{money(balance)}</td></tr>
  </table>
  <p style="{font}margin:14px 0 0;font-size:13px;color:#6b7280">The invoice is attached as a PDF.</p>
</td></tr>
<tr><td style="padding:20px 24px 4px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border:1px solid #e5e7eb;border-radius:8px;padding:6px 18px">{details}</table>
</td></tr>
<tr><td style="padding:16px 24px 4px">
  <p style="{font}margin:0 0 6px;font-size:15px;color:#2563eb;text-align:center">Invoice Details</p>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0">{items}{pays}
  <tr><td colspan="2" style="{font}padding:10px 0 0;font-size:15px;color:#111827;font-weight:bold">Balance Due</td>
      <td style="{font}padding:10px 0 0;font-size:15px;color:#111827;font-weight:bold;text-align:right">{money(balance)}</td></tr>
  </table>
  <div style="margin-top:12px">{notes}</div>
</td></tr>
<tr><td style="padding:20px 24px 28px;text-align:center;border-top:1px solid #f3f4f6">
  <p style="{font}margin:0 0 4px;font-size:17px;color:#111827">{e(issuer)}</p>
  {contact}
  <p style="{font}margin:18px 0 0;font-size:14px;color:#374151">Please email <a href="mailto:{e(email)}" style="color:#2563eb">{e(email)}</a> if you have any questions.</p>
  <p style="{font}margin:10px 0 0;font-size:14px;color:#374151">Thanks for your business!</p>
</td></tr>
</table></td></tr></table></body></html>"""

    # The text alternative must expose the same line details as the HTML and PDF.
    text_details = ['Invoice Details']
    for it in p.get('items') or []:
        amount = Decimal(str(it['rate'])) * Decimal(str(it['qty']))
        text_details.append('{} | {} × {} | {}'.format(
            it['title'], qty(it['qty']), money(it['rate']), money(amount)))
        if it.get('description'):
            text_details.append(it['description'])
    for pay in p.get('payments') or []:
        what = 'Payment {}'.format(pay.get('date', ''))
        if pay.get('check_number'):
            what += ' (check #{})'.format(pay['check_number'])
        text_details.append('{} | -{}'.format(what, money(pay['amount'])))
    text_details.append('Balance Due: {}'.format(money(balance)))
    text_details.extend(p.get('notes') or [])

    text = '\n'.join([
        subject, '', p.get('title', ''), issuer, '',
        'Status: {}'.format(label),
        'Balance Due: {}'.format(money(balance)), '',
        'Invoice #: {}'.format(p['number']),
        'Billed To: {}'.format(billed[0]),
        'Date Issued: {}'.format(p.get('date_issued', '')),
        'Due Date: {}'.format(p.get('due_date', '')),
        'Total: {}'.format(money(total)),
        'Balance: {}'.format(money(balance)), '',
        'The invoice is attached as a PDF.', '',
        *text_details, '',
        issuer, phone, address, '',
        'Please email {} if you have any questions.'.format(email),
        'Thanks for your business!'])
    return subject, body, text


def main():
    payload, out = sys.argv[1], sys.argv[2]
    with open(payload) as f:
        p = json.load(f)
    subject, body, text = build(p)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, 'email.html'), 'w') as f:
        f.write(body)
    with open(os.path.join(out, 'email.txt'), 'w') as f:
        f.write(text)
    print(json.dumps({'subject': subject}))


if __name__ == '__main__':
    main()
