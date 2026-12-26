-- Additive IPv6 and proxy fields for external static IP registrations.
-- Existing IPv4 registrations and broker assignments are preserved.
ALTER TABLE "static_ip_servers"
  ADD COLUMN IF NOT EXISTS "public_ipv6" TEXT,
  ADD COLUMN IF NOT EXISTS "ip_family" TEXT NOT NULL DEFAULT 'IPV4',
  ADD COLUMN IF NOT EXISTS "proxy_host_encrypted" TEXT,
  ADD COLUMN IF NOT EXISTS "proxy_port" INTEGER,
  ADD COLUMN IF NOT EXISTS "proxy_username_encrypted" TEXT,
  ADD COLUMN IF NOT EXISTS "proxy_password_encrypted" TEXT,
  ADD COLUMN IF NOT EXISTS "proxy_protocol" TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS "static_ip_servers_public_ipv6_key"
  ON "static_ip_servers" ("public_ipv6");
