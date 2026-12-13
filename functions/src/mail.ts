/**
 * Tayfa — E-posta gönderimi (SendGrid v3)
 * ------------------------------------------------------------------
 * Secret: `firebase functions:secrets:set SENDGRID_API_KEY`
 * Gönderen adresi SendGrid'de doğrulanmış olmalı.
 *
 * Anahtar yoksa (emülatör/geliştirme) e-posta gönderilmez, konsola düşer
 * ve fonksiyon `false` döner — akış kırılmaz.
 */

import { defineSecret } from 'firebase-functions/params';

export const SENDGRID_API_KEY = defineSecret('SENDGRID_API_KEY');

const FROM_EMAIL = process.env.MAIL_FROM || 'no-reply@tayfa.app';
const FROM_NAME = 'Tayfa';

export interface MailPayload {
  to: string;
  subject: string;
  html: string;
  text?: string;
}

export async function sendMail(payload: MailPayload): Promise<boolean> {
  const key = process.env.SENDGRID_API_KEY;
  if (!key) {
    console.warn('[mail] SENDGRID_API_KEY tanımlı değil, e-posta atlandı →', payload.to);
    console.log(payload.subject, '\n', payload.text ?? payload.html.replace(/<[^>]+>/g, ' '));
    return false;
  }

  const res = await fetch('https://api.sendgrid.com/v3/mail/send', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${key}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      personalizations: [{ to: [{ email: payload.to }] }],
      from: { email: FROM_EMAIL, name: FROM_NAME },
      subject: payload.subject,
      content: [
        { type: 'text/plain', value: payload.text ?? payload.html.replace(/<[^>]+>/g, ' ') },
        { type: 'text/html', value: payload.html },
      ],
    }),
  });

  if (!res.ok) {
    console.error('[mail] SendGrid hata', res.status, await res.text());
    return false;
  }
  return true;
}

export function parentApprovalEmail(opts: {
  parentEmail: string;
  childNickname: string;
  approveUrl: string;
  rejectUrl: string;
  code: string;
}): MailPayload {
  return {
    to: opts.parentEmail,
    subject: `Tayfa — ${opts.childNickname} için ebeveyn onayı gerekiyor`,
    text:
      `Merhaba,\n\n${opts.childNickname} Tayfa'ya katılmak istiyor. ` +
      `Tayfa 14-16 yaş için ebeveyn kontrollü bir arkadaşlık uygulamasıdır; flört yoktur.\n\n` +
      `Onaylamak için: ${opts.approveUrl}\nReddetmek için: ${opts.rejectUrl}\n\n` +
      `Onay kodun: ${opts.code}\n\nOnay vermezsen hesap hiçbir zaman aktif olmaz ve veri işlenmez.\n`,
    html: `
      <div style="font-family:system-ui,sans-serif;max-width:520px;margin:auto">
        <h2 style="color:#6C63FF">Tayfa</h2>
        <p><strong>${escapeHtml(opts.childNickname)}</strong> Tayfa'ya katılmak istiyor.</p>
        <p>Tayfa, 14-16 yaş gençler için <b>ebeveyn kontrollü</b> arkadaşlık uygulamasıdır.
           Flört, konum, fotoğraf ve link paylaşımı yoktur.</p>
        <p style="font-size:15px">Onay kodun: <b style="font-size:20px;letter-spacing:3px">${opts.code}</b></p>
        <p>
          <a href="${opts.approveUrl}" style="background:#6C63FF;color:#fff;padding:12px 22px;border-radius:8px;text-decoration:none;display:inline-block">Onayla</a>
          &nbsp;&nbsp;
          <a href="${opts.rejectUrl}" style="color:#c0392b;text-decoration:none">Reddet</a>
        </p>
        <p style="color:#888;font-size:12px">Onay vermezsen hesap hiçbir zaman aktif olmaz ve hiçbir veri işlenmez.</p>
      </div>`,
  };
}

export function escapeHtml(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}
