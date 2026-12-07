CREATE TABLE "risk_disclaimer_acceptances" (
  "id" TEXT NOT NULL,
  "user_id" TEXT NOT NULL,
  "tenant_id" TEXT,
  "disclaimer_version" TEXT NOT NULL,
  "accepted_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "ip_address" TEXT,
  "user_agent" TEXT,
  CONSTRAINT "risk_disclaimer_acceptances_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "risk_disclaimer_acceptances_user_id_accepted_at_idx"
ON "risk_disclaimer_acceptances"("user_id", "accepted_at");

CREATE INDEX "risk_disclaimer_acceptances_tenant_id_accepted_at_idx"
ON "risk_disclaimer_acceptances"("tenant_id", "accepted_at");

ALTER TABLE "risk_disclaimer_acceptances"
ADD CONSTRAINT "risk_disclaimer_acceptances_user_id_fkey"
FOREIGN KEY ("user_id") REFERENCES "users"("id")
ON DELETE RESTRICT ON UPDATE CASCADE;
