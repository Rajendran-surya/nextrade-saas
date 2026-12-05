# Project Status — Prisma P1010 Diagnosis

## Current State
- **Repository**: Rajendran-surya/nextrade-saas (main branch)
- **Docker**: Running (PostgreSQL 15 + Redis 7)
- **Database**: `algo_trading` (owned by `trading_user`) — resides inside Docker container
- **Prisma Version**: 5.22.0
- **Error**: P1010: User `trading_user` was denied access on database `algo_trading.public`

## Diagnosis — CRITICAL FINDING: Port Conflict

### Root Cause: Mac Host PostgreSQL vs Docker Container

**The Mac host has its own PostgreSQL installation running on `localhost:5432`. This conflicts with Docker's PostgreSQL container which is also mapped to port 5432.**

When connecting from the Mac host operating system:
- `localhost:5432` → Routes to **Mac host's PostgreSQL** (not Docker container)
- Docker container's PostgreSQL is on a different network namespace

### Evidence

| Connection Source | Target | Result |
|---|---|---|
| `psql -U trading_user -h localhost -d algo_trading` (Mac host) | Mac host's PostgreSQL | ❌ "role trading_user does not exist" |
| `docker exec nextrade-postgres psql -U trading_user -h localhost -d algo_trading` | Docker container | ✅ Works perfectly |
| Node.js `pg` from Mac host | Mac host's PostgreSQL | ❌ "role trading_user does not exist" |
| SQL privilege checks inside Docker container | Docker container's database | ✅ All pass (CONNECT, USAGE, CREATE) |

### Why Prisma Fails
Prisma CLI runs on the Mac host. When it reads `DATABASE_URL` from `.env`, it connects to `localhost:5432`, which is the Mac host's PostgreSQL — **not** the Docker container's database. The Mac host's PostgreSQL doesn't have:
- The `trading_user` role
- The `algo_trading` database  
- The public schema with proper permissions

### Docker Port Mapping
```
Docker container nextrade-postgres: 5432->5432/tcp
Mac host: Also has PostgreSQL on localhost:5432
↑ PORT CONFLICT ↑
```

### Resolution Options

**Option 1: Stop Mac host's PostgreSQL**
- Stop/localize the host's PostgreSQL so Docker container's 5432 is exclusive
- Then all connections from `localhost:5432` route to Docker container

**Option 2: Use different port for Docker**
- Change Docker's PostgreSQL to a different host port (e.g., 5433)
- Update DATABASE_URL to use the new port

**Option 3: Use Docker network networking**
- Use `host.docker.internal` or container bridge IP in DATABASE_URL
- This routes connections specifically to the Docker container

**Option 4: Prisma `host` parameter**
- Specify `host` in Prisma datasource to explicitly point to Docker's network IP

## Steps Taken
1. ✅ Docker containers started (PostgreSQL + Redis)
2. ✅ SQL privilege checks inside Docker container — all pass
3. ❌ `prisma db push` fails — connects to wrong PostgreSQL
4. ✅ Identified port 5432 conflict between Mac host and Docker
5. ⏳ Awaiting Project Lead resolution

## Next Steps (Pending)
- Project Lead to decide on port conflict resolution approach
- Once resolved: test `prisma db push` with correct database endpoint
- Continue with Flutter app setup

## Status
**Blocked by port conflict** — Mac host PostgreSQL Docker port mapping issue. Cannot proceed with Prisma database operations until endpoint is clarified.