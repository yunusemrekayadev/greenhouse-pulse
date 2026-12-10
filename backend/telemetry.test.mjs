import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { influxClient, prepareSchema } from './influx.mjs';
import { createApi } from './server.mjs';
import { history } from './simulator.mjs';
import { checkedBatch, lineProtocol, windowFor } from './telemetry.mjs';

const fixed = Date.UTC(2026, 5, 1, 12, 14);
const readKey = randomBytes(32).toString('hex');
const ingestKey = randomBytes(32).toString('hex');
const duration = 60000;
const sample = (sensor, age, temperature, humidity) => ({ sensor, at: fixed - age * duration, temperature, humidity });

async function serve(t, database) {
  const server = createApi(database, { readKey, ingestKey, clock: () => fixed }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  return async (path, key, body) => {
    const result = await fetch(base + path, {
      method: body === undefined ? 'GET' : 'POST',
      headers: { ...(key && { Authorization: `Bearer ${key}` }), 'Content-Type': 'application/json' },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
    return { status: result.status, body: await result.json() };
  };
}

test('keeps the interval on an epoch-aligned grid and validates the entire ingest batch', () => {
  const window = windowFor('6h', fixed);
  assert.equal(window.until - window.from, 6 * 60 * duration);
  assert.equal(window.from % (15 * duration), 0);
  assert.equal(window.until - fixed, duration);
  assert.throws(() => windowFor('48h', fixed), { code: 'invalid' });
  const valid = sample('north', 4, 23, 55);
  assert.match(lineProtocol(checkedBatch({ readings: [valid] }, fixed)), /temperature_c=23\.000,humidity_pct=55\.000/);
  assert.throws(() => checkedBatch({ readings: [valid, valid] }, fixed), { code: 'invalid' });
  assert.throws(() => checkedBatch({ readings: [valid, sample('south', 5, 20, 110)] }, fixed), { code: 'invalid' });
  assert.throws(() => checkedBatch({ readings: [sample('north', -4, 23, 55)] }, fixed), { code: 'invalid' });
});

test('simulated history includes regular readings and missing time windows in both zones', () => {
  const points = history(fixed);
  assert.equal(points.filter((point) => point.sensor === 'north').at(-1).at, fixed - 4 * duration);
  assert.ok(points.length < 576);
  assert.ok(points.some((point) => point.temperature > 29));
  assert.ok(points.some((point) => point.humidity > 76));
});

test('enforces distinct read and ingest credentials before touching telemetry', async (t) => {
  const api = await serve(t, {
    write: () => assert.fail('Unexpected database write'),
    dashboard: () => assert.fail('Unexpected database read'),
  });
  assert.equal((await api('/health')).status, 200);
  assert.equal((await api('/v1/dashboard?sensor=north&range=6h')).status, 401);
  assert.equal((await api('/v1/dashboard?sensor=north&range=6h', ingestKey)).status, 401);
  assert.equal((await api('/v1/readings', readKey, { readings: [] })).status, 401);
  assert.equal((await api('/v1/dashboard?sensor=north&range=6h&range=24h', readKey)).status, 400);
  assert.equal((await api('/v1/readings', ingestKey, { readings: [sample('north', 5, 100, 53)] })).status, 400);
});

test('InfluxDB computes actual min, max, means and gaps after validated writes', {
  skip: process.env.PULSE_LIVE_TEST !== '1',
}, async (t) => {
  const url = new URL(process.env.PULSE_INFLUX_URL ?? 'http://127.0.0.1:18181');
  assert.equal(url.hostname, '127.0.0.1');
  const database = influxClient({ ...process.env, PULSE_DATABASE: 'greenhouse_pulse_tests' });
  await prepareSchema(database);
  const api = await serve(t, database);
  const readings = [sample('north', 20, 18, 60), sample('north', 16, 30, 78),
    sample('north', 2, 22, 52), sample('south', 3, 20, 54)];
  assert.equal((await api('/v1/readings', ingestKey, { readings })).status, 202);
  assert.equal((await api('/v1/readings', ingestKey, { readings })).status, 202);
  const result = await api('/v1/dashboard?sensor=north&range=6h', readKey);
  assert.equal(result.status, 200);
  assert.deepEqual(result.body.latest, { at: fixed - 2 * duration, temperature: 22, humidity: 52 });
  assert.deepEqual(result.body.buckets.at(-2), {
    at: Date.UTC(2026, 5, 1, 11, 45), count: 2,
    temperature: { mean: 24, min: 18, max: 30 }, humidity: { mean: 69, min: 60, max: 78 },
  });
  assert.equal(result.body.buckets.length, 24);
  const gaps = result.body.buckets.filter((bucket) => bucket.count === 0);
  assert.equal(gaps.length, 22);
  assert.ok(gaps.every((bucket) => bucket.temperature === null && bucket.humidity === null));
  const south = await api('/v1/dashboard?sensor=south&range=24h', readKey);
  assert.equal(south.body.buckets.reduce((total, bucket) => total + bucket.count, 0), 1);
  assert.equal(south.body.bucketMinutes, 60);
});
