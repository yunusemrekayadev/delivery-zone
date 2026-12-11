# Delivery Zone

A fleet dashboard for dispatch teams that need to see when a vehicle enters or leaves a delivery area. The app shows vehicle positions, recent trails, and time-stamped crossing events.

[![Delivery Zone CI](https://github.com/yunusemrekayadev/delivery-zone/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/yunusemrekayadev/delivery-zone/actions/workflows/ci.yml)

## Screenshots

### Light theme

| Fleet map | Vehicle details | Crossings |
| --- | --- | --- |
| <img src="docs/screenshots/map.png" width="200" alt="Fleet map with the live status pill, the yellow advance button, and the schematic map with overlapping zones"> | <img src="docs/screenshots/vehicle.png" width="200" alt="Zone chips, vehicle picker, and the selected vehicle card with last fix and source"> | <img src="docs/screenshots/events.png" width="200" alt="Enter and exit crossings with colored direction tiles and filter chips"> |

| Settings |
| --- |
| <img src="docs/screenshots/settings.png" width="200" alt="Settings with preference and demo connection cards"> |

### Dark theme

| Fleet map | Vehicle details | Crossings |
| --- | --- | --- |
| <img src="docs/screenshots/map-dark.png" width="200" alt="Fleet map with the live status pill, the yellow advance button, and the schematic map with overlapping zones in the dark theme"> | <img src="docs/screenshots/vehicle-dark.png" width="200" alt="Zone chips, vehicle picker, and the selected vehicle card with last fix and source in the dark theme"> | <img src="docs/screenshots/events-dark.png" width="200" alt="Enter and exit crossings with colored direction tiles and filter chips in the dark theme"> |

| Settings |
| --- |
| <img src="docs/screenshots/settings-dark.png" width="200" alt="Settings with preference and demo connection cards in the dark theme"> |

### Turkish

| Filo haritası | Bölge geçişleri | Araç (koyu) | Ayarlar (koyu) |
| --- | --- | --- | --- |
| <img src="docs/screenshots/map-tr.png" width="200" alt="Turkish fleet map"> | <img src="docs/screenshots/events-tr.png" width="200" alt="Turkish crossings"> | <img src="docs/screenshots/vehicle-tr-dark.png" width="200" alt="Turkish vehicle details in the dark theme"> | <img src="docs/screenshots/settings-tr-dark.png" width="200" alt="Turkish settings in the dark theme"> |

Every screen is also captured as `*-tr.png` and `*-tr-dark.png` in [`docs/screenshots`](docs/screenshots).

## Features

- Inspect vehicle positions, recent trails, geofence coverage, and a schematic map with zoom and pan.
- Filter enter and exit events by direction and vehicle.
- Replay a fictional route through two overlapping zones from the demo.
- Reopen the last encrypted fleet snapshot while offline.
- Use the interface in English or Turkish with light, dark, or system appearance.

## Design and theming

The interface uses Material 3 with an electric route-blue palette and a signal yellow accent for the replay action. All tokens live in [`lib/core/theme.dart`](lib/core/theme.dart).

- `buildFleetTheme(Brightness)` derives the color scheme from a blue seed (`#2F4BB0`) with tuned cool surfaces and styles cards, chips, filled inputs, buttons, switches, the navigation bar and rail, dialogs, and snack bars in one place.
- The `FleetPalette` theme extension holds the hero gradient, the yellow accent, the live and cached status colors, enter and exit colors, and three distinct zone colors that the map, the zone chips, and the vehicle card share. Each token has a light and a dark value, and widgets read them through `context.fleet`.
- The schematic map draws its labels with the theme font, the link status pill shows a live dot when the gateway is reachable, and crossings use green and coral direction tiles.
- The app follows the system light or dark mode by default, and Settings can force either one. Every screen is designed for both English and Turkish.

## Technology and decisions

| Technology | Role |
| --- | --- |
| Flutter 3.47.7, Dart 3.13.5, Material 3 | Responsive navigation, localized controls, and an accessible schematic map. Position, membership, and history also appear in text. |
| Feature-first layers, Riverpod, go_router | Separate drawing and navigation from the location model. Riverpod injects adapters and manages selected vehicles, polling, and offline state. |
| PostgreSQL 18 with PostGIS 3.7 | Use a GiST index and `ST_Covers` for point-in-polygon lookup. Store each fix, the vehicle sequence, and crossing events in one transaction. |
| Redis | Cache the latest committed position with a 45-second TTL. PostgreSQL verifies the sequence and supplies the position on cache miss, expiry, or failure. |
| AES-256-GCM and OS secure storage | Encrypt the device's last fleet snapshot. Bind it to the configured workspace and store credentials and encryption keys in the OS vault. |
| Node.js 24, GitHub Actions | Provide authenticated read/telemetry endpoints and verify code, coverage, the Android APK, and real storage integrations. |

## Architecture

```mermaid
flowchart LR
  Sensor["Telemetry producer"] -->|Write key| API["Node.js gateway"]
  App["Flutter dispatch app"] -->|Read key| API
  App --> Mobile["Encrypted device snapshot"]
  API --> PG["PostgreSQL + PostGIS"]
  API --> Redis["Redis latest position"]
  PG --> Event["Transactional crossing history"]
```

For each vehicle, the gateway locks its row, validates the incoming sequence and observation time, and resolves every zone that covers the point. The first fix establishes a baseline. Later fixes compare zone sets and append an enter or exit event for each changed membership. A repeated sequence with the same normalized payload returns the original fix and event IDs. A changed replay or a previously unseen lower sequence returns a conflict.

A polygon boundary counts as inside. Overlapping zones are evaluated independently. Crossing times are the observation times of accepted fixes. If a vehicle goes through an entire zone between samples, the gateway has no observed transition to record. The schematic uses the stored WGS84 geometry, a north indicator, and an approximate scale. The demo uses fictional depot names and routes. [PostGIS coverage predicate](https://postgis.net/docs/ST_Covers.html) · [Redis key expiry](https://redis.io/docs/latest/commands/expire/)

## Data model

```mermaid
erDiagram
  DELIVERY_VEHICLE ||--o{ DELIVERY_FIX : emits
  DELIVERY_FIX ||--o{ DELIVERY_CROSSING : records
  DELIVERY_ZONE ||--o{ DELIVERY_CROSSING : has
  DELIVERY_VEHICLE {
    string id PK
    string label
    int latest_sequence
  }
  DELIVERY_FIX {
    string vehicle_id PK
    int sequence PK
    timestamp observed_at
    point position "WGS84"
    string zone_ids "coverage at observation"
  }
  DELIVERY_ZONE {
    string id PK
    string label
    polygon area "WGS84, GiST index"
  }
  DELIVERY_CROSSING {
    long id PK
    string vehicle_id FK
    int sequence FK
    string zone_id FK
    string direction
    timestamp observed_at
  }
```

Redis key `delivery-zone:v1:<vehicle-id>` contains the latest position and covered zones. A sequence-guarded update prevents delayed cache writes from replacing newer positions. The overview uses a PostgreSQL repeatable-read transaction and accepts Redis data only when it matches the committed sequence.

## Project structure

```text
delivery-zone/
├── .github/workflows/ci.yml
├── android/
├── ios/
├── assets/demo_fleet.json
├── backend/
│   ├── cache.mjs
│   ├── compose.yml
│   ├── configure.mjs
│   ├── protocol.mjs
│   ├── replay.mjs
│   ├── schema.sql
│   ├── server.mjs
│   ├── store.mjs
│   └── zone.test.mjs
├── integration_test/
├── lib/
│   ├── core/
│   ├── features/fleet/
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── l10n/
│   └── main.dart
├── test/
└── pubspec.yaml
```

## Run the demo

Install Flutter 3.47.7 and start an Android emulator or connect a device. Run these commands from the project root. An iOS build requires macOS and Xcode.

```sh
flutter pub get --enforce-lockfile
flutter run
```

Select **Advance route** to move Van 07 through both zones. Open **Crossings** to examine the resulting enter and exit events. **Simulate offline mode** in Settings shows the last cached map and events.

## Run with PostGIS and Redis

Install Node.js 24 and Docker Compose.

```sh
npm --prefix backend ci
node backend/configure.mjs --prepare
docker compose --env-file backend/.env -p delivery-zone -f backend/compose.yml up -d --wait
node --env-file=backend/.env backend/configure.mjs --demo
node --env-file=backend/.env backend/server.mjs
```

The ignored `backend/.env` contains generated credentials. The fixture exposes PostGIS on host port 18544, Redis on 18639, and the gateway on 18793. The initializer applies `backend/schema.sql` and inserts demo vehicles and zones when `--demo` is supplied.

Copy the root `.env.example` to an ignored `.env`. In the Android Emulator use `http://10.0.2.2:18793/` as `ZONE_API_URL`.

```sh
flutter run --dart-define-from-file=.env
```

Open Settings and enter `ZONE_READ_KEY` from `backend/.env`. In another shell, run the fixture replay.

```sh
node --env-file=backend/.env backend/replay.mjs
```

The CLI sends seven timestamped fixes with the write key. The app polls every 12 seconds while it is running. Use **Refresh fleet** to request an immediate update.

## Telemetry API

| Method and route | Credential | Response |
| --- | --- | --- |
| `GET /health` | None | Gateway process health. |
| `GET /v1/session` | Read key | Verifies the dispatch credential. |
| `GET /v1/overview` | Read key | Zone polygons, fleet heads and recent trails, and up to 100 crossings. |
| `POST /v1/fixes` | Write key | Accepted fix, crossing IDs and replay status. |

Send `vehicleId`, an increasing integer `sequence`, `longitude`, `latitude`, and a UTC ISO-8601 `observedAt`. The gateway accepts known vehicles, rounds coordinates to six decimals, and validates timestamps within the past 48 hours and up to five minutes ahead of gateway time. Use a separate read and write key.

For deployment, apply the schema with a migration role, register vehicle IDs and valid SRID-4326 facility polygons, and run the gateway behind HTTPS ingress on a private database network. Keep the Redis key prefix distinct per deployed workspace. Set both database URLs and credentials through the deployment environment. Redis can be omitted for PostgreSQL-only reads. Host limits and a retention policy for location history belong in the deployment configuration. The included configuration serves one fleet and its trusted telemetry producers.

## Tests and delivery

```sh
flutter analyze --no-pub
flutter test --no-pub --coverage
dart run tool/check_coverage.dart
npm --prefix backend test
flutter test --no-pub integration_test -d emulator-5554
```

Set `ZONE_LIVE_TEST=1` and run `node --env-file=backend/.env --test backend/zone.test.mjs` with the fixture running. This verifies boundary coverage, overlap, duplicate and delayed telemetry, credential scope, TTL expiry, and recovery from a mismatched cache entry.

For live Android integration, pass an ignored JSON defines file with `ZONE_BACKEND=postgis`, the emulator API origin as `ZONE_API_URL`, and the fixture keys as `ZONE_TEST_READ` and `ZONE_TEST_WRITE`. Live integration clears the read credential after receiving events and reopens the last snapshot from encrypted storage.

GitHub Actions verifies the app, gates Flutter line coverage at 60%, runs the storage and emulator tests, and attaches a demo APK. The `main`, `dev`, and `test` branches have matching GitHub environments for verified previews. Use Conventional Commits, such as `fix: preserve crossing IDs on telemetry retry`.

## Next improvements

Add per-device telemetry credentials, configurable GPS jitter handling, a retention policy, and background dispatch notifications.

## License

[MIT](LICENSE).
