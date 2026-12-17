import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

const canonicalHost = 'savitsky.82-115-51-36.sslip.io';
const canonicalUrl = `https://${canonicalHost}`;
const retiredHost = 'savitsky.87-192-248-137.sslip.io';

async function source(path) {
  return readFile(new URL(`../${path}`, import.meta.url), 'utf8');
}

test('public metadata and deployment use the canonical HTTPS URL', async () => {
  const files = await Promise.all([
    source('compose.yaml'),
    source('scripts/deploy-native.sh'),
    source('src/app/layout.tsx'),
    source('src/app/opengraph-image.tsx'),
  ]);

  for (const file of files) {
    assert.doesNotMatch(file, new RegExp(retiredHost.replaceAll('.', '\\.')));
  }
  assert.match(files[0], new RegExp(canonicalUrl.replaceAll('.', '\\.')));
  assert.match(files[1], new RegExp(canonicalUrl.replaceAll('.', '\\.')));
  assert.match(files[2], new RegExp(canonicalUrl.replaceAll('.', '\\.')));
  assert.match(files[3], new RegExp(canonicalHost.replaceAll('.', '\\.')));
});

test('Nginx isolates the museum host and redirects HTTP to trusted HTTPS', async () => {
  const nginx = await source('deploy/native/nginx-savitsky.conf');

  assert.match(nginx, new RegExp(`server_name ${canonicalHost.replaceAll('.', '\\.')};`));
  assert.match(nginx, /return 301 https:\/\/\$host\$request_uri;/);
  assert.match(nginx, /listen 443 ssl http2;/);
  assert.match(nginx, /ssl_protocols TLSv1\.2 TLSv1\.3;/);
  assert.match(nginx, /proxy_pass http:\/\/127\.0\.0\.1:3020;/);
  assert.match(nginx, /Strict-Transport-Security/);
});

test('certificate automation uses ACME validation and a renewal hook', async () => {
  const configure = await source('scripts/configure-https.sh');

  assert.match(configure, /certbot certonly/);
  assert.match(configure, /--webroot/);
  assert.match(configure, /openssl x509 -checkend 2592000/);
  assert.match(configure, /renewal-hooks\/deploy\/reload-nginx/);
});
