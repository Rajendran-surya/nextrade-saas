ALTER TABLE "broker_accounts"
  ADD COLUMN IF NOT EXISTS "auto_login" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "encrypted_totp_secret" TEXT,
  ADD COLUMN IF NOT EXISTS "auto_login_attempt_at" TIMESTAMP(3);
