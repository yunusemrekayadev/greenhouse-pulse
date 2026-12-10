export const sensors = Object.freeze({
  north: { temperature: { low: 18, high: 29 }, humidity: { low: 48, high: 76 } },
  south: { temperature: { low: 17, high: 27 }, humidity: { low: 44, high: 72 } },
});
export const ranges = Object.freeze({ '6h': [6, 15], '12h': [12, 30], '24h': [24, 60] });
const hourMs = 3600000;

export class Problem extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

export function windowFor(range, now) {
  if (!Object.hasOwn(ranges, range)) throw new Problem(400, 'invalid');
  const [hours, minutes] = ranges[range];
  const width = minutes * 60000;
  const until = Math.floor(now / width) * width + width;
  return { from: until - hours * hourMs, until, width, minutes };
}

const isNumber = (number, low, high) => Number.isFinite(number) && number >= low && number <= high;
export const sensorKnown = (id) => typeof id === 'string' && Object.hasOwn(sensors, id);

export function checkedBatch(body, now) {
  if (!Array.isArray(body?.readings) || body.readings.length < 1 || body.readings.length > 300) {
    throw new Problem(400, 'invalid');
  }
  const identities = new Set();
  return body.readings.map((row) => {
    if (!sensorKnown(row?.sensor) || !Number.isSafeInteger(row.at) ||
        !isNumber(row.at, now - 48 * hourMs, now + 120000) ||
        !isNumber(row.temperature, -40, 85) || !isNumber(row.humidity, 0, 100)) {
      throw new Problem(400, 'invalid');
    }
    const identity = `${row.sensor}:${row.at}`;
    if (identities.has(identity)) throw new Problem(400, 'invalid');
    identities.add(identity);
    return { sensor: row.sensor, at: row.at, temperature: row.temperature, humidity: row.humidity };
  });
}

export function lineProtocol(rows) {
  return rows.map((item) => (
    `climate,sensor=${item.sensor} temperature_c=${item.temperature.toFixed(3)},humidity_pct=${item.humidity.toFixed(3)} ${item.at}`
  )).join('\n');
}

export function utcMillis(value) {
  if (typeof value !== 'string') throw new Error('Invalid InfluxDB timestamp');
  const explicit = /(?:Z|[+-]\d\d:\d\d)$/.test(value) ? value : `${value}Z`;
  const time = Date.parse(explicit);
  if (!Number.isFinite(time)) throw new Error('Invalid InfluxDB timestamp');
  return time;
}

function metric(mean, min, max) {
  if (![mean, min, max].every(Number.isFinite)) throw new Error('Invalid aggregate fields');
  return { mean, min, max };
}

export function shapeDashboard(sensor, range, now, aggregates, newest) {
  const window = windowFor(range, now);
  const grouped = new Map(aggregates.map((row) => [utcMillis(row.bucket), row]));
  const buckets = [];
  for (let at = window.from; at < window.until; at += window.width) {
    const values = grouped.get(at);
    if (!values) {
      buckets.push({ at, count: 0, temperature: null, humidity: null });
      continue;
    }
    if (!Number.isSafeInteger(values.samples) || values.samples < 1) throw new Error('Invalid sample count');
    buckets.push({
      at, count: values.samples,
      temperature: metric(values.temp_avg, values.temp_min, values.temp_max),
      humidity: metric(values.hum_avg, values.hum_min, values.hum_max),
    });
  }
  const latest = newest == null ? null : {
    at: utcMillis(newest.time),
    temperature: newest.temperature_c,
    humidity: newest.humidity_pct,
  };
  return { sensor, range, generatedAt: now, bucketMinutes: window.minutes, limits: sensors[sensor], latest, buckets };
}
