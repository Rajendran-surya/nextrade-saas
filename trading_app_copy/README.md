# NextraTrade — Flutter Trading SaaS

Premium dark Flutter Web client for the supplied NestJS + PostgreSQL trading backend.

## Requirements

- Flutter SDK compatible with the `environment.sdk` constraint in `pubspec.yaml`
- Node.js compatible with the backend package
- PostgreSQL running and reachable through `DATABASE_URL`

## Backend setup

```bash
cd backend
cp .env.example .env
# Edit DATABASE_URL and set a strong, private JWT_SECRET
npm ci
npx prisma generate
npm run build
```

For a brand-new database, review the schema and take a backup before applying it:

```bash
npx prisma db push
npm run seed
```

The seed source defines a development account: `admin@platform.local` / `Admin@123`. Use it only in a local test database and change/remove it before any shared or production deployment.

Start the API:

```bash
npm run start
```

API health: `http://localhost:4001/api/v1/health`
Swagger: `http://localhost:4001/api/docs`

## Flutter Web setup and launch

In a second terminal:

```bash
cd trading_app_copy
flutter pub get
flutter run -d chrome --release --web-port=52590
```

Open `http://localhost:52590` if Chrome does not open automatically.

The client currently connects to `http://localhost:4001`. For deployment, configure a secure HTTPS API origin and do not expose local development credentials.

## Current implementation notes

- Responsive dark workspace with collapsible desktop navigation and mobile drawer.
- Login and persisted-session restoration use the backend auth endpoints.
- Overview and resource lists request live API data; failed/unauthorized endpoints show an explicit error instead of fabricated records.
- Trading groups, broker accounts, watchlists, signals, executions, users, roles, tenants, subscriptions, notifications, settings, menus/modules and audit views are wired to the corresponding backend GET routes where present.
- The supplied backend does not currently expose every feature implied by the product (for example a complete order placement API, positions/holdings APIs, live market-data provider credentials, and broker-specific order lifecycle guarantees). Those cannot be represented as production-ready just by adding UI. They need implementation and broker sandbox testing before real-money use.
- Flutter SDK was not available in the build environment used to prepare this archive. Run `flutter analyze` and `flutter build web --release` locally before acceptance; this archive is not represented as a verified Flutter build.
