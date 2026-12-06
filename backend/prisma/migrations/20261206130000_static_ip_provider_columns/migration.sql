-- Additive, repeat-safe sync for the E2E Networks static-IP lifecycle fields.
-- Existing server/payment records are preserved.
ALTER TABLE "static_ip_servers"
  ADD COLUMN IF NOT EXISTS "provider_resource_id" TEXT,
  ADD COLUMN IF NOT EXISTS "provider_project_id" TEXT,
  ADD COLUMN IF NOT EXISTS "provider_region" TEXT,
  ADD COLUMN IF NOT EXISTS "payment_gateway" TEXT,
  ADD COLUMN IF NOT EXISTS "payment_link_id" TEXT,
  ADD COLUMN IF NOT EXISTS "payment_reference_id" TEXT,
  ADD COLUMN IF NOT EXISTS "payment_status" TEXT NOT NULL DEFAULT 'PENDING',
  ADD COLUMN IF NOT EXISTS "amount_paid" DECIMAL(10, 2),
  ADD COLUMN IF NOT EXISTS "provisioning_error" TEXT,
  ADD COLUMN IF NOT EXISTS "gateway_status" TEXT NOT NULL DEFAULT 'NOT_CONFIGURED',
  ADD COLUMN IF NOT EXISTS "ip_verified_at" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "route_status" TEXT NOT NULL DEFAULT 'NOT_CONFIGURED';

CREATE UNIQUE INDEX IF NOT EXISTS "static_ip_servers_payment_link_id_key"
  ON "static_ip_servers" ("payment_link_id");

CREATE UNIQUE INDEX IF NOT EXISTS "static_ip_servers_payment_reference_id_key"
  ON "static_ip_servers" ("payment_reference_id");
