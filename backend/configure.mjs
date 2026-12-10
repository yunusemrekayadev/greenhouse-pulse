import { randomBytes } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { setTimeout } from 'node:timers/promises';
import { influxClient, prepareSchema } from './influx.mjs';

const localEnv = new URL('.env', import.meta.url);
const adminFile = new URL('.local/influx-admin.json', import.meta.url);

async function prepare() {
  await mkdir(new URL('.local/', import.meta.url), { recursive: true, mode: 0o700 });
  const initial = 'apiv3_' + randomBytes(48).toString('base64url');
  try {
    await writeFile(adminFile, JSON.stringify({ name: '_admin', token: initial }), { flag: 'wx', mode: 0o644 });
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
  }
  const { token } = JSON.parse(await readFile(adminFile, 'utf8'));
  if (typeof token !== 'string' || !token.startsWith('apiv3_')) throw new Error('Invalid local token file.');
  const settings = [
    'PULSE_INFLUX_URL=http://127.0.0.1:18181', 'PULSE_DATABASE=greenhouse_pulse', `PULSE_INFLUX_TOKEN=${token}`,
    `PULSE_READ_KEY=${randomBytes(32).toString('hex')}`,
    `PULSE_INGEST_KEY=${randomBytes(32).toString('hex')}`,
    'PULSE_API_URL=http://127.0.0.1:8795/', 'PULSE_PORT=8795', 'PULSE_BIND=127.0.0.1',
  ].join('\n');
  try {
    await writeFile(localEnv, settings + '\n', { flag: 'wx', mode: 0o600 });
    console.log('Created the ignored local environment and admin token file.');
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
    console.log('Kept the existing local environment and admin token file.');
  }
}

async function configure() {
  const origin = new URL(process.env.PULSE_INFLUX_URL ?? 'http://127.0.0.1:18181');
  let ready = false;
  for (let attempt = 0; attempt < 30; attempt++) {
    try {
      if ((await fetch(new URL('/health', origin), { signal: AbortSignal.timeout(2500),
        headers: { Authorization: `Bearer ${process.env.PULSE_INFLUX_TOKEN}` }, redirect: 'error' })).ok) {
        ready = true;
        break;
      }
    } catch {
      // The container may still be initializing.
    }
    await setTimeout(1000);
  }
  if (!ready) throw new Error('InfluxDB did not become ready.');
  await prepareSchema(influxClient());
  console.log('Greenhouse Pulse database and climate table are ready.');
}

if (process.argv.includes('--prepare')) await prepare();
else await configure();
