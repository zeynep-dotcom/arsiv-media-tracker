/**
 * Şifre sıfırlama e-postası (Türkçe, logolu).
 *
 * E-posta programları modern CSS'i desteklemediği için düzen tablolarla ve
 * satır içi stillerle kurulur. Logo görünmezse yerine "ARŞİV" yazısı çıkar.
 */

const RED = '#E30613';
const INK = '#1B1B1F';
const MUTED = '#6B6B73';
const LINE = '#ECECEF';

/** HTML içine güvenle yazmak için kaçış. */
export function escapeHtml(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/**
 * @param {{email: string, link: string, origin: string}} p
 *   origin: logonun sunulduğu adres (Worker'ın kendi adresi)
 * @returns {{subject: string, html: string, text: string}}
 */
export function resetEmail({ email, link, origin }) {
  const subject = 'ARŞİV şifreni sıfırla';
  const safeEmail = escapeHtml(email);
  const safeLink = escapeHtml(link);
  const logo = escapeHtml(`${origin}/logo.png`);

  const html = `<!DOCTYPE html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<title>${subject}</title>
</head>
<body style="margin:0;padding:0;background:#F4F4F6;">
<div style="display:none;max-height:0;overflow:hidden;">Yeni şifreni belirlemek için bağlantı içeride. Bağlantı 1 saat geçerli.</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F4F6;">
  <tr>
    <td align="center" style="padding:32px 16px;">
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:520px;background:#FFFFFF;border-radius:16px;border:1px solid ${LINE};">
        <tr>
          <td align="center" style="padding:36px 32px 8px;">
            <img src="${logo}" width="200" alt="ARŞİV" style="display:block;width:200px;max-width:100%;height:auto;border:0;font-family:Arial,Helvetica,sans-serif;font-size:40px;font-weight:900;color:${RED};">
          </td>
        </tr>
        <tr>
          <td align="center" style="padding:8px 32px 0;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0">
              <tr>
                <td width="28" height="5" style="background:${RED};border-radius:3px;font-size:0;line-height:0;">&nbsp;</td>
                <td width="8" style="font-size:0;line-height:0;">&nbsp;</td>
                <td width="28" height="5" style="background:#7FB2E5;border-radius:3px;font-size:0;line-height:0;">&nbsp;</td>
                <td width="8" style="font-size:0;line-height:0;">&nbsp;</td>
                <td width="28" height="5" style="background:#B266F0;border-radius:3px;font-size:0;line-height:0;">&nbsp;</td>
              </tr>
            </table>
          </td>
        </tr>
        <tr>
          <td style="padding:28px 32px 0;font-family:Arial,Helvetica,sans-serif;color:${INK};">
            <h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;font-weight:700;">Şifreni sıfırla</h1>
            <p style="margin:0 0 8px;font-size:15px;line-height:1.6;">
              <strong>${safeEmail}</strong> hesabı için şifre sıfırlama isteği aldık.
              Yeni şifreni belirlemek için aşağıdaki butona dokun.
            </p>
          </td>
        </tr>
        <tr>
          <td align="center" style="padding:24px 32px;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0">
              <tr>
                <td align="center" bgcolor="${RED}" style="border-radius:10px;">
                  <a href="${safeLink}" target="_blank" style="display:inline-block;padding:14px 28px;font-family:Arial,Helvetica,sans-serif;font-size:16px;font-weight:700;color:#FFFFFF;text-decoration:none;border-radius:10px;">Yeni şifre belirle</a>
                </td>
              </tr>
            </table>
          </td>
        </tr>
        <tr>
          <td style="padding:0 32px 28px;font-family:Arial,Helvetica,sans-serif;color:${MUTED};font-size:13px;line-height:1.6;">
            <p style="margin:0 0 12px;">Bağlantı <strong>1 saat</strong> geçerli ve yalnızca bir kez kullanılabilir.</p>
            <p style="margin:0 0 12px;">Bu isteği sen yapmadıysan bu e-postayı yok sayabilirsin; şifren değişmez.</p>
            <p style="margin:0;">Buton çalışmazsa bu bağlantıyı tarayıcına yapıştır:<br>
              <a href="${safeLink}" target="_blank" style="color:${RED};word-break:break-all;">${safeLink}</a>
            </p>
          </td>
        </tr>
        <tr>
          <td align="center" style="padding:18px 32px;border-top:1px solid ${LINE};font-family:Arial,Helvetica,sans-serif;color:${MUTED};font-size:12px;letter-spacing:1px;">
            ARŞİV · FİLM · DİZİ · KİTAP · OYUN
          </td>
        </tr>
      </table>
    </td>
  </tr>
</table>
</body>
</html>`;

  const text = [
    'ARŞİV · Şifreni sıfırla',
    '',
    `${email} hesabı için şifre sıfırlama isteği aldık.`,
    'Yeni şifreni belirlemek için bu bağlantıyı aç:',
    link,
    '',
    'Bağlantı 1 saat geçerli ve yalnızca bir kez kullanılabilir.',
    'Bu isteği sen yapmadıysan bu e-postayı yok sayabilirsin; şifren değişmez.',
  ].join('\n');

  return { subject, html, text };
}
