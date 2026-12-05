# NextraTrade — Local Development Source

This archive contains the Flutter Web client and NestJS API from the supplied project, plus local PostgreSQL/Redis setup. It is a development/testing starter, not a production or live-trading release.

## Requirements on macOS

Install:
- VS Code
- Flutter SDK (and add `flutter/bin` to your PATH)
- Node.js 20 or newer and npm
- Docker Desktop (start Docker Desktop before continuing)
- Google Chrome

Verify in the VS Code terminal:

```bash
flutter --version
node --version
npm --version
docker --version
docker compose version
```

## Step 1 — Open the project

Unzip the archive. In VS Code choose **File → Open Folder** and select the extracted `nextrade_saas` folder (the folder containing `backend`, `trading_app_copy`, and `docker-compose.yml`).

## Step 2 — Start PostgreSQL and Redis

Open VS Code Terminal 1 at the project root:

```bash
docker compose up -d
```

Wait until both containers are healthy in Docker Desktop. PostgreSQL is exposed on port 5432 and Redis on port 6379.

## Step 3 — Configure and start the backend

Open VS Code Terminal 2:

```bash
cd backend
cp .env.example .env
npm ci
npx prisma generate
npx prisma db push
npm run seed
npm run build
npm run start
```

`npx prisma db push` is for this new local development database. Do not run it against a database containing important data without reviewing the schema and taking a backup.

The seed creates this local test login:

- Email: `admin@platform.local`
- Password: `Admin@123`

This is a public development credential. Use only on your own local test database; change it before any shared or production use.

Backend checks:
- Health: http://localhost:4001/api/v1/health
- Swagger: http://localhost:4001/api/docs

Health should return `status: ok` and `database: connected`.

## Step 4 — Start Flutter Web in Chrome

Open VS Code Terminal 3 at the project root:

```bash
cd trading_app_copy
flutter pub get
flutter run -d chrome --release --web-port=52590 --dart-define=API_BASE_URL=http://localhost:4001
```

If Chrome does not open automatically, visit:

http://localhost:52590

Keep Terminals 1, 2, and 3 running while testing. Stop Flutter with `Ctrl+C` in Terminal 3, stop the backend with `Ctrl+C` in Terminal 2, and stop local database services from the project root with:

```bash
docker compose down
```

To keep the database contents for the next run, use `docker compose down` (do not add `-v`).

## Important scope and verification notes

- The Flutter app's default API URL is `http://localhost:4001`; the command above sets it explicitly for local Chrome testing.
- The uploaded backend provides authentication and several administration/trading-resource endpoints, but the supplied code does **not** establish a complete production order-placement API, complete positions/holdings/P&L endpoints, verified live market-data connectivity, or proven broker order lifecycle guarantees.
- Some frontend screens may therefore show empty data or API errors where the matching backend endpoint is not implemented. Do not interpret a screen rendering or a seeded login as proof that live orders work.
- No real broker credentials are included. Do not connect a live account or place real-money orders with this development build. Complete broker sandbox and end-to-end testing first.
- The Flutter SDK is not available in the preparation environment, so this source has not been verified here with `flutter analyze` or `flutter build web`. Run those checks locally before accepting it. The previous white-page fix source is included, but a successful local Chrome launch still needs to be confirmed on your Mac.
