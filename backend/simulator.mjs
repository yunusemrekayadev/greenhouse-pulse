import { setTimeout } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { sensors } from './telemetry.mjs';

const step = 5 * 60000;

export function sample(sensor, at) {
  const minutes = Math.floor(at / 60000) % 360;
  const sun = Math.sin(minutes / 360 * Math.PI * 2);
  const north = sensor === 'north';
  const bump = Math.max(0, 1 - Math.abs(minutes - 108) / 40);
  const wet = Math.max(0, 1 - Math.abs(minutes - 295) / 45);
  return {
    sensor, at,
    temperature: Number(((north ? 23.7 : 21.4) + sun * 3.5 + bump * 6.5).toFixed(2)),
    humidity: Number(((north ? 59 : 54) - sun * 10 + wet * 14).toFixed(2)),
  };
}

export function history(now) {
  const last = Math.floor(now / step) * step;
  const points = [];
  for (let offset = 287; offset >= 0; offset--) {
    const at = last - offset * step;
    for (const sensor of Object.keys(sensors)) {
      const phase = Math.floor(at / 60000) % 360;
      if (offset > 6 && (sensor === 'north' ? phase >= 167 && phase < 255 : phase >= 22 && phase < 105)) continue;
      points.push(sample(sensor, at));
    }
  }
  return points;
}

async function push(rows) {
  const base = new URL(process.env.PULSE_API_URL ?? 'http://127.0.0.1:8795/');
  for (let index = 0; index < rows.length; index += 250) {
    const response = await fetch(new URL('v1/readings', base), {
      method: 'POST', signal: AbortSignal.timeout(15000), redirect: 'error',
      headers: { Authorization: `Bearer ${process.env.PULSE_INGEST_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ readings: rows.slice(index, index + 250) }),
    });
    if (!response.ok) throw new Error(`The telemetry API rejected samples (${response.status}).`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!process.env.PULSE_INGEST_KEY) throw new Error('Set PULSE_INGEST_KEY for the simulator.');
  const initial = history(Date.now());
  await push(initial);
  console.log(`Sent ${initial.length} simulated readings.`);
  if (process.argv.includes('--follow')) {
    const stop = new AbortController();
    for (const signal of ['SIGTERM', 'SIGINT']) process.once(signal, () => stop.abort());
    while (!stop.signal.aborted) {
      const next = Math.floor(Date.now() / step) * step + step;
      try {
        await setTimeout(Math.max(0, next - Date.now()), undefined, { signal: stop.signal });
      } catch (error) {
        if (error.name === 'AbortError') break;
        throw error;
      }
      await push(Object.keys(sensors).map((sensor) => sample(sensor, next)));
      console.log('Sent the next sensor readings.');
    }
  }
}
