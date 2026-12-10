import { createHash, timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { influxClient } from './influx.mjs';
import { checkedBatch, Problem, sensorKnown, windowFor } from './telemetry.mjs';

const hash = (value) => createHash('sha256').update(value).digest();
export const validKey = (value) => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);

function allowed(request, expected) {
  const bearer = request.headers.authorization;
  if (typeof bearer !== 'string' || !bearer.startsWith('Bearer ') ||
      !timingSafeEqual(hash(bearer), expected)) throw new Problem(401, 'unauthorized');
}

async function readJson(request) {
  if (request.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json') {
    throw new Problem(415, 'invalid');
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 32768) throw new Problem(413, 'invalid');
    chunks.push(chunk);
  }
  try {
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks)));
  } catch {
    throw new Problem(400, 'invalid');
  }
}

export function createApi(database, { readKey, ingestKey, clock = Date.now }) {
  if (!validKey(readKey) || !validKey(ingestKey) || readKey === ingestKey) {
    throw new Error('Set separate 64-digit hexadecimal read and ingest keys.');
  }
  const reader = hash(`Bearer ${readKey}`);
  const writer = hash(`Bearer ${ingestKey}`);
  return createServer({ headersTimeout: 7000, requestTimeout: 16000 }, async (req, res) => {
    function send(status, body) {
      if (res.destroyed) return;
      res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
      res.end(JSON.stringify(body));
    }
    try {
      const url = new URL(req.url, 'http://localhost');
      if (req.method === 'GET' && url.pathname === '/health') return send(200, { ok: true });
      if (req.method === 'GET' && url.pathname === '/v1/dashboard') {
        allowed(req, reader);
        const sensor = url.searchParams.get('sensor');
        const range = url.searchParams.get('range');
        if (!sensorKnown(sensor) || url.searchParams.getAll('sensor').length !== 1 ||
            url.searchParams.getAll('range').length !== 1) throw new Problem(400, 'invalid');
        const now = clock();
        windowFor(range, now);
        return send(200, await database.dashboard(sensor, range, now));
      }
      if (req.method === 'POST' && url.pathname === '/v1/readings') {
        allowed(req, writer);
        const rows = checkedBatch(await readJson(req), clock());
        await database.write(rows);
        return send(202, { accepted: rows.length });
      }
      send(404, { code: 'missing' });
    } catch (error) {
      if (error instanceof Problem) {
        send(error.status, { code: error.code });
      } else {
        console.error('Telemetry request failed', { type: error?.constructor.name, status: error?.status });
        send(503, { code: 'unavailable' });
      }
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const server = createApi(influxClient(), { readKey: process.env.PULSE_READ_KEY, ingestKey: process.env.PULSE_INGEST_KEY });
  server.listen(Number(process.env.PULSE_PORT ?? 8795), process.env.PULSE_BIND ?? '127.0.0.1',
    () => console.log('Greenhouse Pulse API is listening.'));
  for (const signal of ['SIGTERM', 'SIGINT']) process.once(signal, () => server.close());
}
