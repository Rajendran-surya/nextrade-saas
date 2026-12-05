ALTER TABLE "orders"
  ADD COLUMN IF NOT EXISTS "brokerOrderId" TEXT,
  ADD COLUMN IF NOT EXISTS "clientOrderId" TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS "signalExecutionJobs_tenantId_idempotencyKey_key"
  ON "signalExecutionJobs" ("tenantId", "idempotencyKey");
