// Çalıştırmak için: cd email_worker && npm test   (Node 20+; internet gerekmez)
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

import worker, { LIMITS, clearTokenCache } from '../src/index.js';
import { escapeHtml, resetEmail } from '../src/email_template.js';

const ORIGIN = 'https://arsiv-eposta.ornek.workers.dev';
const OOB = 'https://arsiv-app-9c310.firebaseapp.com/__/auth/action?mode=resetPassword&oobCode=KOD&apiKey=X&lang=en';

/** Testler için gerçek bir RSA anahtarı (PEM). */
async function testPrivateKeyPem() {
  const pair = await crypto.subtle.generateKey(
    { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
    true,
    ['sign', 'verify'],
  );
  const der = new Uint8Array(await crypto.subtle.exportKey('pkcs8', pair.privateKey));
  const b64 = Buffer.from(der).toString('base64').match(/.{1,64}/g).join('\n');
  // Servis hesabı JSON'undaki gibi satır sonları "\n" yazısı olarak.
  return `-----BEGIN PRIVATE KEY-----\\n${b64.replace(/\n/g, '\\n')}\\n-----END PRIVATE KEY-----\\n`;
}
const PEM = await testPrivateKeyPem();

class MemoryKV {
  constructor() { this.map = new Map(); }
  async get(key) { return this.map.get(key) ?? null; }
  async put(key, value) { this.map.set(key, value); }
}

let env;
let calls;
let firebaseReply;
let brevoStatus;

beforeEach(() => {
  clearTokenCache();
  env = {
    FIREBASE_PROJECT_ID: 'arsiv-app-9c310',
    SA_CLIENT_EMAIL: 'eposta@arsiv-app-9c310.iam.gserviceaccount.com',
    SA_PRIVATE_KEY: PEM,
    BREVO_API_KEY: 'brevo-test',
    SENDER_EMAIL: 'gonderen@ornek.com',
    LIMITS: new MemoryKV(),
  };
  calls = [];
  firebaseReply = { status: 200, body: { email: 'akif@ornek.com', oobLink: OOB } };
  brevoStatus = 201;
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), init });
    if (String(url).startsWith('https://oauth2.googleapis.com/token')) {
      return Response.json({ access_token: 'google-token', expires_in: 3600 });
    }
    if (String(url).includes('identitytoolkit')) {
      return Response.json(firebaseReply.body, { status: firebaseReply.status });
    }
    if (String(url).startsWith('https://api.brevo.com')) {
      return new Response('{}', { status: brevoStatus });
    }
    throw new Error(`beklenmeyen istek: ${url}`);
  };
});

function post(body, { ip = '1.2.3.4', path = '/sifre-sifirla' } = {}) {
  return worker.fetch(
    new Request(`${ORIGIN}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'CF-Connecting-IP': ip },
      body: typeof body === 'string' ? body : JSON.stringify(body),
    }),
    env,
  );
}

const brevoCalls = () => calls.filter((c) => c.url.startsWith('https://api.brevo.com'));

test('başarılı istek: Firebase bağlantısı alınır, logolu Türkçe e-posta gider', async () => {
  const res = await post({ email: ' Akif@Ornek.com ' });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });

  // Google anahtarı servis hesabıyla imzalı JWT ile alınır.
  const tokenBody = new URLSearchParams(calls[0].init.body);
  assert.equal(tokenBody.get('grant_type'), 'urn:ietf:params:oauth:grant-type:jwt-bearer');
  const [, payload] = tokenBody.get('assertion').split('.');
  const claims = JSON.parse(Buffer.from(payload, 'base64url').toString());
  assert.equal(claims.iss, env.SA_CLIENT_EMAIL);

  // Firebase'den yalnızca bağlantı istenir; Firebase e-posta göndermez.
  const fb = calls.find((c) => c.url.includes('identitytoolkit'));
  assert.match(fb.url, /projects\/arsiv-app-9c310\/accounts:sendOobCode$/);
  assert.equal(fb.init.headers.Authorization, 'Bearer google-token');
  assert.deepEqual(JSON.parse(fb.init.body), {
    requestType: 'PASSWORD_RESET',
    email: 'akif@ornek.com',
    returnOobLink: true,
  });

  // Brevo'ya ARŞİV adıyla gider; bağlantı Türkçe sayfayı açar.
  const [brevo] = brevoCalls();
  assert.equal(brevo.init.headers['api-key'], 'brevo-test');
  const mail = JSON.parse(brevo.init.body);
  assert.deepEqual(mail.sender, { name: 'ARŞİV', email: 'gonderen@ornek.com' });
  assert.deepEqual(mail.to, [{ email: 'akif@ornek.com' }]);
  assert.equal(mail.subject, 'ARŞİV şifreni sıfırla');
  assert.ok(mail.htmlContent.includes(`${ORIGIN}/logo.png`));
  assert.ok(mail.htmlContent.includes('oobCode=KOD&amp;apiKey=X&amp;lang=tr'));
  assert.ok(mail.textContent.includes('oobCode=KOD&apiKey=X&lang=tr'));
  assert.ok(!mail.textContent.includes('lang=en'));
});

test('kayıtlı olmayan adres: aynı cevap, e-posta gitmez', async () => {
  firebaseReply = { status: 400, body: { error: { message: 'EMAIL_NOT_FOUND' } } };
  const res = await post({ email: 'yok@ornek.com' });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });
  assert.equal(brevoCalls().length, 0);
});

test('numaralandırma koruması: bağlantısız cevap da "kayıtlı değil" sayılır', async () => {
  firebaseReply = { status: 200, body: { kind: 'identitytoolkit#GetOobConfirmationCodeResponse', email: 'yok@ornek.com' } };
  const res = await post({ email: 'yok@ornek.com' });
  assert.deepEqual(await res.json(), { ok: true });
  assert.equal(brevoCalls().length, 0);
});

test('bozuk istekler Türkçe mesaja çevrilecek kodlarla reddedilir', async () => {
  assert.equal((await post('{bozuk')).status, 400);
  assert.deepEqual(await (await post('null')).json(), { error: 'invalid-request' });
  assert.deepEqual(await (await post({})).json(), { error: 'missing-email' });
  assert.deepEqual(await (await post({ email: 'akif' })).json(), { error: 'invalid-email' });
  assert.deepEqual(await (await post({ email: `${'a'.repeat(250)}@b.co` })).json(), { error: 'invalid-email' });
  assert.equal((await post('x'.repeat(2000))).status, 400);
  assert.equal(calls.length, 0);
});

test('yanlış adres ve yöntem', async () => {
  assert.equal((await post({ email: 'a@b.co' }, { path: '/baska' })).status, 404);
  const get = await worker.fetch(new Request(`${ORIGIN}/sifre-sifirla`), env);
  assert.equal(get.status, 405);
});

test('aynı adrese 1 dakika içinde ikinci e-posta gitmez', async () => {
  await post({ email: 'akif@ornek.com' });
  const second = await post({ email: 'akif@ornek.com' });
  assert.deepEqual(await second.json(), { ok: true });
  assert.equal(brevoCalls().length, 1);
});

test('bir IP saatte en fazla sınır kadar istek atabilir', async () => {
  for (let i = 0; i < LIMITS.perIpPerHour; i++) {
    assert.equal((await post({ email: `kisi${i}@ornek.com` })).status, 200);
  }
  const res = await post({ email: 'fazla@ornek.com' });
  assert.equal(res.status, 429);
  assert.deepEqual(await res.json(), { error: 'too-many-requests' });
  // Başka IP etkilenmez.
  assert.equal((await post({ email: 'diger@ornek.com' }, { ip: '5.6.7.8' })).status, 200);
});

test('günlük sınır dolunca 503 (uygulama Firebase e-postasına döner)', async () => {
  const day = new Date().toISOString().slice(0, 10);
  await env.LIMITS.put(`gun:${day}`, String(LIMITS.perDay));
  const res = await post({ email: 'akif@ornek.com' });
  assert.equal(res.status, 503);
  assert.equal(brevoCalls().length, 0);
});

test('Firebase ya da Brevo çalışmazsa 502', async () => {
  firebaseReply = { status: 500, body: { error: { message: 'INTERNAL' } } };
  assert.equal((await post({ email: 'a@ornek.com' })).status, 502);

  firebaseReply = { status: 200, body: { oobLink: OOB } };
  brevoStatus = 401;
  assert.equal((await post({ email: 'b@ornek.com' })).status, 502);
});

test('Google anahtarı önbellekten kullanılır', async () => {
  await post({ email: 'a@ornek.com' });
  await post({ email: 'b@ornek.com' });
  assert.equal(calls.filter((c) => c.url.startsWith('https://oauth2')).length, 1);
});

test('e-posta şablonu kullanıcı verisini kaçışlar', () => {
  assert.equal(escapeHtml(`<a href="x">'&`), '&lt;a href=&quot;x&quot;&gt;&#39;&amp;');
  const { html } = resetEmail({ email: '<b>@x.co', link: 'https://x.co/?a=1&b=2', origin: ORIGIN });
  assert.ok(!html.includes('<b>@x.co'));
  assert.ok(html.includes('&lt;b&gt;@x.co'));
  assert.ok(html.includes('https://x.co/?a=1&amp;b=2'));
});
