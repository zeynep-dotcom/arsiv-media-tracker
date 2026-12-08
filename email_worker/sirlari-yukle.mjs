// Gizli bilgileri Cloudflare'e yükler; hiçbiri ekrana yazılmaz, Git'e girmez.
//
//   node sirlari-yukle.mjs <servis-hesabi.json>
//
// Sırayla sorar: Brevo API anahtarı, Brevo'da doğrulanan gönderen e-postası.
// Bitince servis hesabı dosyasını silmeni hatırlatır.
import { readFileSync, writeFileSync, rmSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { createInterface } from 'node:readline/promises';

const keyPath = process.argv[2];
if (!keyPath) {
  console.error('Kullanım: node sirlari-yukle.mjs <servis-hesabi.json>');
  process.exit(1);
}

const sa = JSON.parse(readFileSync(keyPath, 'utf8'));
if (!sa.client_email?.startsWith('arsiv-eposta@') || !sa.private_key) {
  console.error('Bu dosya arsiv-eposta servis hesabının anahtarı değil.');
  process.exit(1);
}

const rl = createInterface({ input: process.stdin, output: process.stdout });
const brevoKey = (await rl.question('Brevo API anahtarı (xkeysib-...): ')).trim();
const sender = (await rl.question('Brevo’da doğrulanan gönderen e-postası: ')).trim();
rl.close();
if (!brevoKey.startsWith('xkeysib-') || !sender.includes('@')) {
  console.error('Brevo anahtarı "xkeysib-" ile başlamalı, gönderen bir e-posta olmalı.');
  process.exit(1);
}

const dir = mkdtempSync(join(tmpdir(), 'arsiv-sir-'));
const file = join(dir, 'sirlar.json');
try {
  writeFileSync(file, JSON.stringify({
    SA_CLIENT_EMAIL: sa.client_email,
    SA_PRIVATE_KEY: sa.private_key,
    BREVO_API_KEY: brevoKey,
    SENDER_EMAIL: sender,
  }));
  execFileSync('npx', ['wrangler', 'secret', 'bulk', file], { stdio: 'inherit', shell: true });
  console.log('\nTamam. Şimdi servis hesabı dosyasını sil:', keyPath);
} finally {
  rmSync(dir, { recursive: true, force: true });
}
