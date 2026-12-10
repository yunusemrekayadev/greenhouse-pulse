# Greenhouse Pulse

Greenhouse Pulse helps small greenhouse teams see how temperature and humidity move through the day. Select a greenhouse and time range, then review the trend or open the timeline for the observed minimum, maximum, and sample count in each window. The Android demo runs with simulated sensors.

[![Greenhouse Pulse CI](https://github.com/yunusemrekayadev/greenhouse-pulse/actions/workflows/ci.yml/badge.svg)](https://github.com/yunusemrekayadev/greenhouse-pulse/actions/workflows/ci.yml)

| Overview | Timeline |
| --- | --- |
| <img src="docs/screenshots/overview.png" width="300" alt="The dashboard shows latest greenhouse temperature and humidity, with gaps and threshold crossings on a time-series chart"> | <img src="docs/screenshots/timeline.png" width="300" alt="The timeline lists measurement windows with observed minimum and maximum values and an explicit missing window"> |

## Features

- Monitor North and South greenhouse sensors in 6-, 12-, or 24-hour views. The app refreshes every 30 seconds while open and also supports manual refresh.
- Plot average temperature or humidity and show the actual minimum and maximum. A window is flagged when any observed reading falls outside its configured target.
- Keep missing intervals explicit. The trend stops at a gap, and the timeline labels that interval as having no readings.
- Distinguish older sensor readings from an offline app. The last successfully loaded view is encrypted on the device and labeled when displayed offline.
- Use English or Turkish, with light, dark, and system appearance. The timeline provides a text view of the graph’s measurements and gaps.
- Seed a day of fictional readings or keep the simulator running to generate new readings every five minutes.

## Architecture

Flutter and Dart provide the mobile dashboard. Riverpod injects repositories, storage, and the clock, and tracks the sensor and time window so a slow result cannot replace a newer selection. go_router handles navigation. The chart uses Flutter’s canvas and splits the path at null windows. Results and exceptions describe service, credential, and storage failures.

The Node.js gateway uses InfluxDB 3 Core’s authenticated HTTP APIs to validate and ingest readings and run bounded SQL aggregates. Separate reader and ingestion keys limit what each client can do. The Flutter app stores the read key and last view with platform-backed secure storage. SharedPreferences holds theme and language. [InfluxDB SQL aggregation](https://docs.influxdata.com/influxdb3/core/query-data/sql/aggregate-select/) · [InfluxDB line-protocol API](https://docs.influxdata.com/influxdb3/core/write-data/http-api/v3-write-lp/)

```mermaid
flowchart LR
  Sensors["Sensors or Node simulator"] -->|Ingest key| API["Node.js telemetry gateway"]
  UI["Flutter dashboard and timeline"] --> State["Riverpod controller"]
  State --> Domain["Domain models and chart gaps"]
  State --> Store["Encrypted read key and last view"]
  State --> Repo["Demo or HTTP repository"]
  Repo -->|Read key| API
  API -->|Line protocol and SQL| Influx["InfluxDB 3 Core"]
```

```text
greenhouse-pulse/
├── .github/workflows/ci.yml
├── android/ and ios/
├── backend/
│   ├── compose.yml             Disposable InfluxDB stack
│   ├── configure.mjs          Local secrets and schema bootstrap
│   ├── influx.mjs             Authenticated SQL and line-protocol client
│   ├── server.mjs             Reader and sensor ingestion routes
│   ├── simulator.mjs          Historical and continuing test readings
│   ├── telemetry.mjs          Validation and time grid
│   └── telemetry.test.mjs     API and InfluxDB checks
├── docs/screenshots/
├── integration_test/         Android telemetry flow
├── lib/
│   ├── core/                  Dependency wiring and preferences
│   ├── features/telemetry/
│   │   ├── data/              Simulator, API, and secure device storage
│   │   ├── domain/            Readings, thresholds, and plot segments
│   │   └── presentation/      Riverpod, screens, and chart painter
│   ├── l10n/                  English and Turkish resources
│   └── main.dart
├── test/                      Flutter unit and widget tests
├── tool/                      Coverage gate and Gradle configuration
└── pubspec.yaml
```

## InfluxDB schema

| Column in `climate` | Type | Meaning |
| --- | --- | --- |
| `time` | Timestamp | UTC reading timestamp. The API accepts Unix milliseconds and specifies millisecond precision in writes. |
| `sensor` | Tag | `north` or `south`. The tag and timestamp identify a reading. |
| `temperature_c` | Float64 | Temperature in Celsius. |
| `humidity_pct` | Float64 | Relative humidity as a value from 0 to 100. |

The SQL query uses `date_bin` on a UTC grid, with 15-, 30-, or 60-minute windows depending on the selected range. It returns the count, average, minimum, and maximum for each metric. The gateway adds all missing windows with count zero and null aggregates. The last window can be partial. Timestamp labels use the phone’s local time. Thresholds are demo configuration in [backend/telemetry.mjs](backend/telemetry.mjs).

## Run the app

Use Flutter **3.47.7** and the Android SDK. iOS requires macOS, Xcode, and an iOS 15 or newer runner.

```bash
flutter pub get --enforce-lockfile
flutter run
```

### Run against local InfluxDB

Install Node.js 24+ and Docker Compose v2. The preparation command creates an ignored server environment and an offline admin token file inside an owner-only directory on Linux. Compose mounts the token file read-only and binds InfluxDB to loopback at port 18181. The gateway listens on loopback at port 8795.

```bash
node backend/configure.mjs --prepare
docker compose -p greenhouse-pulse -f backend/compose.yml up -d
node --env-file=backend/.env backend/configure.mjs
node --env-file=backend/.env backend/server.mjs
```

In a second terminal, seed the readings and launch Android. Add `--follow` to the simulator command when you want to keep sending readings, and run the Android command in a separate terminal.

```bash
node --env-file=backend/.env backend/simulator.mjs
flutter run --dart-define=PULSE_BACKEND=influx --dart-define=PULSE_API_URL=http://10.0.2.2:8795/
```

In the app, open **Settings** and enter `PULSE_READ_KEY` from `backend/.env`. The Android emulator reaches the host as `10.0.2.2`. Use an HTTPS gateway endpoint for a hosted app. Keep InfluxDB private and its token, reader key, and ingestion key in server-managed secrets. [InfluxDB preconfigured tokens](https://docs.influxdata.com/influxdb3/core/admin/tokens/admin/preconfigured/)

### Gateway endpoints

| Endpoint | Access and response |
| --- | --- |
| `GET /health` | Gateway liveness. |
| `GET /v1/dashboard?sensor=north&range=6h` | Read bearer key. Returns targets, latest reading, and a fixed grid of windows. |
| `POST /v1/readings` | Ingestion bearer key. Accepts an object with a `readings` array of 1–300 measurements. Each measurement has `sensor`, `at` (Unix milliseconds), `temperature`, and `humidity`. |

The gateway validates the entire batch before writing. Repeated writes at the same tag and timestamp keep one point. The inputs and chart are monitoring features. Greenhouse equipment operates independently.

## Tests and GitHub Actions

```bash
flutter analyze
flutter test --coverage
dart run tool/check_coverage.dart
flutter test integration_test -d emulator-5554
node --test backend/telemetry.test.mjs
# Run against the disposable InfluxDB instance.
PULSE_LIVE_TEST=1 node --env-file=backend/.env --test backend/telemetry.test.mjs
```

The tests cover bounded ingest, credential separation, InfluxDB aggregation and duplicate timestamps, chart gaps, stale selections, offline recovery, and the Android dashboard flow. GitHub Actions enforces at least 60% Flutter line coverage, builds the downloadable Android demo APK, and runs the Android flow against both demo and real InfluxDB data. The `main`, `dev`, and `test` branches have matching Actions environments for preview records.

## Future work

- Configurable per-crop targets and threshold notifications.
- Per-device ingestion credentials and a sensor status history.
- Longer retention and exports for seasonal analysis.

## License

MIT. See [LICENSE](LICENSE).
