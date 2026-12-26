ALTER TABLE "broker_accounts"
  ADD COLUMN IF NOT EXISTS "auto_login" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "encrypted_totp_secret" TEXT;
