import { lineProtocol, shapeDashboard, windowFor } from './telemetry.mjs';

export class InfluxError extends Error {
  constructor(status, body) {
    super(`InfluxDB request failed (${status}).`);
    this.status = status;
    this.body = body;
  }
}

export function influxClient(env = process.env) {
  const origin = new URL(env.PULSE_INFLUX_URL ?? 'http://127.0.0.1:18181');
  const token = env.PULSE_INFLUX_TOKEN ?? '';
  const database = env.PULSE_DATABASE ?? 'greenhouse_pulse';
  if (!token || origin.username || origin.password ||
      !['http:', 'https:'].includes(origin.protocol) || !/^[a-z][a-z0-9_]{0,47}$/.test(database)) {
    throw new Error('Configure a clean InfluxDB URL, database name and service token.');
  }

  async function request(path, { method = 'POST', body, json = true } = {}) {
    const result = await fetch(new URL(path, origin), {
      method, signal: AbortSignal.timeout(7000), redirect: 'error',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': json ? 'application/json' : 'text/plain' },
      body: body === undefined ? undefined : json ? JSON.stringify(body) : body,
    });
    if (!result.ok) throw new InfluxError(result.status, await result.text());
    if (result.status === 204) return null;
    const text = await result.text();
    return text ? JSON.parse(text) : null;
  }

  function sql(q, params) {
    return request('/api/v3/query_sql', { body: { db: database, q, format: 'json', params } });
  }

  async function write(rows) {
    const search = new URLSearchParams({ db: database, precision: 'millisecond', accept_partial: 'false' });
    await request(`/api/v3/write_lp?${search}`, { body: lineProtocol(rows), json: false });
  }

  async function dashboard(sensor, range, now) {
    const window = windowFor(range, now);
    const params = { sensor, from: new Date(window.from).toISOString(), until: new Date(now).toISOString() };
    const [rows, recent] = await Promise.all([
      sql(`SELECT date_bin(INTERVAL '${window.minutes} minutes', time) AS bucket,
        COUNT(*) AS samples, AVG(temperature_c) AS temp_avg,
        MIN(temperature_c) AS temp_min, MAX(temperature_c) AS temp_max,
        AVG(humidity_pct) AS hum_avg, MIN(humidity_pct) AS hum_min, MAX(humidity_pct) AS hum_max
        FROM climate WHERE sensor = $sensor AND time >= CAST($from AS TIMESTAMP)
          AND time <= CAST($until AS TIMESTAMP) AND temperature_c IS NOT NULL AND humidity_pct IS NOT NULL
        GROUP BY 1 ORDER BY 1`, params),
      sql(`SELECT time, temperature_c, humidity_pct FROM climate
        WHERE sensor = $sensor AND time >= CAST($from AS TIMESTAMP) AND time <= CAST($until AS TIMESTAMP)
          AND temperature_c IS NOT NULL AND humidity_pct IS NOT NULL
        ORDER BY time DESC LIMIT 1`, { ...params, from: new Date(now - 86400000).toISOString() }),
    ]);
    return shapeDashboard(sensor, range, now, rows, recent[0]);
  }

  return { database, request, sql, write, dashboard };
}

export async function prepareSchema(client) {
  try {
    await client.request('/api/v3/configure/database', { body: { db: client.database } });
  } catch (error) {
    if (!(error instanceof InfluxError) || !error.body.toLowerCase().includes('already exists')) throw error;
  }
  try {
    await client.request('/api/v3/configure/table', { body: {
      db: client.database, table: 'climate', tags: ['sensor'], fields: [
        { name: 'temperature_c', type: 'float64' }, { name: 'humidity_pct', type: 'float64' },
      ],
    } });
  } catch (error) {
    if (!(error instanceof InfluxError) || !error.body.toLowerCase().includes('already exists')) throw error;
  }
  await client.sql('SELECT COUNT(*) AS samples FROM climate', {});
}
