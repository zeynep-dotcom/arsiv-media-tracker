/**
 * ARŞİV e-posta sunucusu (Cloudflare Worker).
 *
 * Firebase bu projede e-posta şablonlarını düzenlemeye izin vermediği için
 * şifre sıfırlama e-postasını kendimiz gönderiyoruz:
 *
 *   POST /sifre-sifirla   {"email": "kisi@ornek.com"}
 *     1. Firebase'den şifre sıfırlama bağlantısını alır (e-posta göndermeden).
 *     2. Logolu Türkçe e-postayı Brevo ile gönderir.
 *
 *   GET /logo.png         public/logo.png (e-postadaki logo)
 *
 * Cevaplar:
 *   200 {"ok": true}                 Gönderildi. Adres kayıtlı değilse ya da
 *                                    1 dakika içinde tekrar istendiyse de aynı
 *                                    cevap döner; böylece kimse hangi
 *                                    adreslerin kayıtlı olduğunu öğrenemez.
 *   400 {"error": "invalid-email"}   Uygulama bu kodları Türkçe mesaja çevirir.
 *   429 {"error": "too-many-requests"}
 *   503 / 502                        Günlük sınır doldu ya da bir servis
 *                                    çalışmadı; uygulama Firebase'in kendi
 *                                    e-postasına geri döner.
 *
 * Gizli bilgiler koda yazılmaz, Cloudflare'de "secret" olarak durur:
 *   SA_CLIENT_EMAIL, SA_PRIVATE_KEY  Yalnızca "Firebase Authentication Admin"
 *                                    yetkisi olan servis hesabı
 *   BREVO_API_KEY, SENDER_EMAIL      Brevo anahtarı ve doğrulanmış gönderen
 */
import { resetEmail } from './email_template.js';

export const LIMITS = {
  /** Aynı adrese iki e-posta arasında en az bu kadar saniye. */
  cooldownSeconds: 60,
  /** Bir IP adresinden saatte en fazla bu kadar istek. */
  perIpPerHour: 10,
  /** Günde en fazla bu kadar e-posta (Brevo'nun ücretsiz sınırı 300). */
  perDay: 250,
};

const MAX_BODY_BYTES = 1024;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== '/sifre-sifirla') return json({ error: 'not-found' }, 404);
    if (request.method !== 'POST') return json({ error: 'method-not-allowed' }, 405);

    const email = await readEmail(request);
    if (email === undefined) return json({ error: 'invalid-request' }, 400);
    if (email === '') return json({ error: 'missing-email' }, 400);
    if (email.length > 254 || !EMAIL_RE.test(email)) {
      return json({ error: 'invalid-email' }, 400);
    }

    try {
      const ip = request.headers.get('CF-Connecting-IP') ?? 'bilinmiyor';
      const limit = await checkLimits(env.LIMITS, email, ip, new Date());
      if (limit === 'ip') return json({ error: 'too-many-requests' }, 429);
      if (limit === 'daily') return json({ error: 'daily-limit' }, 503);
      if (limit === 'cooldown') return json({ ok: true });

      const link = await createResetLink(env, email);
      if (link !== null) {
        await sendEmail(env, email, resetEmail({ email, link, origin: url.origin }));
      }
      return json({ ok: true });
    } catch (e) {
      console.error('[sifre-sifirla]', e?.message ?? e);
      return json({ error: 'send-failed' }, 502);
    }
  },
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}

/** Gövdedeki e-postayı okur; gövde bozuksa undefined. */
async function readEmail(request) {
  try {
    const text = await request.text();
    if (text.length > MAX_BODY_BYTES) return undefined;
    const body = JSON.parse(text);
    if (body === null || typeof body !== 'object') return undefined;
    return String(body.email ?? '').trim().toLowerCase();
  } catch {
    return undefined;
  }
}

/**
 * Kötüye kullanıma karşı sınırlar (Cloudflare KV'de tutulur).
 * null → gönderilebilir; 'ip' | 'daily' | 'cooldown' → gönderilmez.
 */
export async function checkLimits(kv, email, ip, now) {
  if (!kv) return null;
  const iso = now.toISOString();
  const ipKey = `ip:${iso.slice(0, 13)}:${ip}`;
  const dayKey = `gun:${iso.slice(0, 10)}`;
  const emailKey = `adres:${await sha256(email)}`;

  const ipCount = Number((await kv.get(ipKey)) ?? 0);
  if (ipCount >= LIMITS.perIpPerHour) return 'ip';
  await kv.put(ipKey, String(ipCount + 1), { expirationTtl: 3600 });

  const dayCount = Number((await kv.get(dayKey)) ?? 0);
  if (dayCount >= LIMITS.perDay) return 'daily';

  if (await kv.get(emailKey)) return 'cooldown';
  await kv.put(emailKey, '1', { expirationTtl: LIMITS.cooldownSeconds });
  await kv.put(dayKey, String(dayCount + 1), { expirationTtl: 2 * 86400 });
  return null;
}

async function sha256(text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/**
 * Firebase'den şifre sıfırlama bağlantısını ister. Firebase bu durumda
 * kendi e-postasını göndermez (returnOobLink). Adres kayıtlı değilse null.
 */
export async function createResetLink(env, email) {
  const token = await googleAccessToken(env);
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/accounts:sendOobCode`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ requestType: 'PASSWORD_RESET', email, returnOobLink: true }),
    },
  );
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const message = data?.error?.message ?? '';
    if (message.startsWith('EMAIL_NOT_FOUND') || message.startsWith('USER_DISABLED')) {
      return null;
    }
    throw new Error(`Firebase ${res.status} ${message}`);
  }
  // E-posta numaralandırma koruması açıkken Firebase kayıtlı olmayan adres
  // için hata yerine bağlantısız bir "tamam" döner.
  if (typeof data.oobLink !== 'string') return null;
  // Bağlantıdan açılan Firebase sayfası da Türkçe olsun.
  const link = new URL(data.oobLink);
  link.searchParams.set('lang', 'tr');
  return link.toString();
}

/** Brevo ile e-posta gönderir. */
async function sendEmail(env, to, { subject, html, text }) {
  const res = await fetch('https://api.brevo.com/v3/smtp/email', {
    method: 'POST',
    headers: {
      'api-key': env.BREVO_API_KEY,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify({
      sender: { name: 'ARŞİV', email: env.SENDER_EMAIL },
      to: [{ email: to }],
      subject,
      htmlContent: html,
      textContent: text,
      tags: ['sifre-sifirlama'],
    }),
  });
  if (!res.ok) throw new Error(`Brevo ${res.status} ${await res.text()}`);
}

// --- Google erişim anahtarı (servis hesabıyla, kütüphanesiz) ---------------

let cachedToken = null;

/** Testler için önbelleği boşaltır. */
export function clearTokenCache() {
  cachedToken = null;
}

async function googleAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt - 60 > now) return cachedToken.value;

  const assertion = await signJwt(
    {
      iss: env.SA_CLIENT_EMAIL,
      scope: [
        'https://www.googleapis.com/auth/cloud-platform',
        'https://www.googleapis.com/auth/identitytoolkit',
        'https://www.googleapis.com/auth/firebase',
      ].join(' '),
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    },
    env.SA_PRIVATE_KEY,
  );
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new Error(`Google token ${res.status} ${data.error ?? ''}`);
  }
  cachedToken = { value: data.access_token, expiresAt: now + (data.expires_in ?? 3600) };
  return cachedToken.value;
}

async function signJwt(claims, privateKeyPem) {
  const encode = (obj) => base64url(new TextEncoder().encode(JSON.stringify(obj)));
  const unsigned = `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode(claims)}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(privateKeyPem),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(unsigned),
  );
  return `${unsigned}.${base64url(new Uint8Array(signature))}`;
}

function pemToDer(pem) {
  // JSON dosyasından kopyalanınca satır sonları "\n" yazısı olarak gelebilir.
  const body = pem
    .replace(/\\n/g, '\n')
    .replace(/-----(BEGIN|END) PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  return Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
}

function base64url(bytes) {
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
