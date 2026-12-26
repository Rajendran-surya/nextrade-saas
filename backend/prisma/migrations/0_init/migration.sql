-- CreateTable
CREATE TABLE "tenants" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "slug" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',

    CONSTRAINT "tenants_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "users" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT,
    "email" TEXT NOT NULL,
    "passwordHash" TEXT,
    "firstName" TEXT,
    "lastName" TEXT,
    "profile_image_url" TEXT,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "roles" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,

    CONSTRAINT "roles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "permissions" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "moduleCode" TEXT,
    "description" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "permissions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_roles" (
    "id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "role_id" TEXT NOT NULL,
    "tenant_id" TEXT,
    "assigned_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_roles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "userPermissions" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "permissionId" TEXT NOT NULL,
    "tenantId" TEXT,
    "granted" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "userPermissions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "rolePermissions" (
    "id" TEXT NOT NULL,
    "roleId" TEXT NOT NULL,
    "permissionId" TEXT NOT NULL,

    CONSTRAINT "rolePermissions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_sessions" (
    "id" SERIAL NOT NULL,
    "user_id" TEXT,
    "tenant_id" TEXT,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "revokedAt" TIMESTAMP(3),
    "refreshToken" TEXT,

    CONSTRAINT "user_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "app_modules" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "description" TEXT,
    "route" TEXT,
    "icon" TEXT,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "sortOrder" INTEGER NOT NULL DEFAULT 0,
    "deletedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "app_modules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appMenus" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "parentId" TEXT,
    "moduleId" TEXT,
    "order" INTEGER NOT NULL DEFAULT 0,
    "route" TEXT,
    "icon" TEXT,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "isVisible" BOOLEAN NOT NULL DEFAULT true,
    "sortOrder" INTEGER NOT NULL DEFAULT 0,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "appMenus_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appPages" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "moduleId" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "route" TEXT,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "appPages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appComponents" (
    "id" TEXT NOT NULL,
    "pageId" TEXT NOT NULL,
    "name" TEXT,
    "type" TEXT,
    "props" JSONB,

    CONSTRAINT "appComponents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appForms" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "pageId" TEXT,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "appForms_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appFormFields" (
    "id" TEXT NOT NULL,
    "formId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "type" TEXT,
    "required" BOOLEAN NOT NULL DEFAULT false,
    "options" JSONB,

    CONSTRAINT "appFormFields_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "appFormActions" (
    "id" TEXT NOT NULL,
    "formId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "type" TEXT,
    "config" JSONB,

    CONSTRAINT "appFormActions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platformSettings" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "category" TEXT,
    "key" TEXT NOT NULL,
    "value" TEXT,
    "isEncrypted" BOOLEAN NOT NULL DEFAULT false,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "platformSettings_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "auditLogs" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "userId" TEXT,
    "action" TEXT NOT NULL,
    "entityType" TEXT,
    "entityId" TEXT,
    "ipAddress" TEXT,
    "userAgent" TEXT,
    "data" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "auditLogs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "subscriptionPlans" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "code" TEXT,
    "price" DECIMAL(65,30),
    "currency" TEXT NOT NULL DEFAULT 'INR',
    "interval" TEXT NOT NULL DEFAULT 'monthly',
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "monthlyPrice" DECIMAL(65,30) NOT NULL DEFAULT 0,
    "limits" JSONB,

    CONSTRAINT "subscriptionPlans_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tenantSubscriptions" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "planId" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',
    "startDate" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "endDate" TIMESTAMP(3),

    CONSTRAINT "tenantSubscriptions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "subscriptionInvoices" (
    "id" TEXT NOT NULL,
    "tenantSubscriptionId" TEXT NOT NULL,
    "amount" DECIMAL(65,30) NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "dueDate" TIMESTAMP(3),
    "paidAt" TIMESTAMP(3),

    CONSTRAINT "subscriptionInvoices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "brokerMaster" (
    "id" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "displayName" TEXT,
    "authType" TEXT NOT NULL DEFAULT 'oauth',
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "brokerMaster_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "groupExecutionConfigs" (
    "id" TEXT NOT NULL,
    "groupId" TEXT NOT NULL,
    "parallelExecution" BOOLEAN NOT NULL DEFAULT true,
    "executeOnMaster" BOOLEAN NOT NULL DEFAULT false,

    CONSTRAINT "groupExecutionConfigs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "brokers" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "displayName" TEXT,
    "authType" TEXT NOT NULL DEFAULT 'oauth',
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "brokers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "brokerAccounts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "brokerId" TEXT NOT NULL,
    "accountName" TEXT,
    "clientId" TEXT,
    "accountStatus" TEXT NOT NULL DEFAULT 'ACTIVE',
    "authStatus" TEXT NOT NULL DEFAULT 'PENDING',
    "connectionStatus" TEXT NOT NULL DEFAULT 'DISCONNECTED',
    "encryptedApiKey" TEXT,
    "encryptedApiSecret" TEXT,
    "encryptedAccessToken" TEXT,
    "encryptedRefreshToken" TEXT,
    "encryptedFeedToken" TEXT,
    "staticIp" TEXT,
    "lastLoginAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "brokerAccounts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "static_ip_servers" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT NOT NULL,
    "provider" TEXT NOT NULL DEFAULT 'SQUARE_BROTHERS',
    "plan_code" TEXT NOT NULL,
    "plan_name" TEXT NOT NULL,
    "monthly_price" DECIMAL(10,2) NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'INR',
    "status" TEXT NOT NULL DEFAULT 'AWAITING_PURCHASE',
    "public_ipv4" TEXT,
    "external_order_ref" TEXT,
    "provider_resource_id" TEXT,
    "provider_project_id" TEXT,
    "provider_region" TEXT,
    "payment_gateway" TEXT,
    "payment_link_id" TEXT,
    "payment_reference_id" TEXT,
    "payment_status" TEXT NOT NULL DEFAULT 'PENDING',
    "amount_paid" DECIMAL(10,2),
    "provisioning_error" TEXT,
    "gateway_status" TEXT NOT NULL DEFAULT 'NOT_CONFIGURED',
    "assigned_broker_account_id" TEXT,
    "ip_verified_at" TIMESTAMP(3),
    "route_status" TEXT NOT NULL DEFAULT 'NOT_CONFIGURED',
    "notes" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "static_ip_servers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "trading_groups" (
    "id" TEXT NOT NULL,
    "tenant_id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "group_code" TEXT,
    "description" TEXT,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',
    "isKillSwitched" BOOLEAN NOT NULL DEFAULT false,
    "masterAccountId" TEXT,
    "maxChildAccounts" INTEGER NOT NULL DEFAULT 50,
    "createdBy" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "trading_groups_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "groupAccounts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "groupId" TEXT NOT NULL,
    "brokerAccountId" TEXT NOT NULL,
    "isMaster" BOOLEAN NOT NULL DEFAULT false,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "isKillSwitched" BOOLEAN NOT NULL DEFAULT false,
    "quantityMultiplier" DOUBLE PRECISION NOT NULL DEFAULT 1,
    "fixedQuantity" INTEGER,
    "productType" TEXT,
    "orderType" TEXT,
    "riskLimitPerOrder" DECIMAL(65,30),
    "riskLimitDaily" DECIMAL(65,30),
    "addedBy" TEXT,

    CONSTRAINT "groupAccounts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "watchlists" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "userId" TEXT,
    "name" TEXT NOT NULL,
    "isDefault" BOOLEAN NOT NULL DEFAULT false,
    "order" INTEGER NOT NULL DEFAULT 0,
    "deletedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "watchlists_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "watchlistSymbols" (
    "id" TEXT NOT NULL,
    "watchlistId" TEXT NOT NULL,
    "instrumentId" TEXT,
    "tenantId" TEXT,
    "order" INTEGER NOT NULL DEFAULT 0,
    "symbol" TEXT,
    "exchange" TEXT,
    "instrumentToken" TEXT,

    CONSTRAINT "watchlistSymbols_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "instruments" (
    "id" TEXT NOT NULL,
    "symbol" TEXT NOT NULL,
    "exchange" TEXT NOT NULL,
    "name" TEXT,
    "instrumentToken" TEXT,
    "expiry" TEXT,
    "strike" DECIMAL(65,30),
    "lotSize" INTEGER,
    "instrumentType" TEXT,
    "tickSize" DECIMAL(65,30),
    "tradingSymbol" TEXT,
    "source" TEXT DEFAULT 'ANGELONE',
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "isActive" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "instruments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tradingSignals" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "tradingGroupId" TEXT,
    "groupId" TEXT,
    "createdById" TEXT,
    "signalCode" TEXT,
    "symbol" TEXT NOT NULL,
    "exchange" TEXT,
    "side" TEXT,
    "entryPrice" DECIMAL(65,30),
    "price" DECIMAL(65,30),
    "quantity" INTEGER,
    "transactionType" TEXT,
    "orderType" TEXT,
    "productType" TEXT,
    "idempotencyKey" TEXT,
    "totalAccounts" INTEGER,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',
    "createdBy" TEXT,
    "payload" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "tradingSignals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "signalExecutionJobs" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "signalId" TEXT,
    "groupId" TEXT,
    "brokerAccountId" TEXT,
    "isMaster" BOOLEAN NOT NULL DEFAULT false,
    "quantity" INTEGER,
    "idempotencyKey" TEXT,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "payload" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "signalExecutionJobs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "executionLogs" (
    "id" TEXT NOT NULL,
    "jobId" TEXT,
    "level" TEXT NOT NULL DEFAULT 'INFO',
    "message" TEXT,
    "data" JSONB,
    "tenantId" TEXT,
    "signalId" TEXT,
    "executionJobId" TEXT,
    "details" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "executionLogs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "orders" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "userId" TEXT,
    "brokerAccountId" TEXT,
    "jobId" TEXT,
    "symbol" TEXT NOT NULL,
    "exchange" TEXT,
    "side" TEXT NOT NULL,
    "quantity" INTEGER NOT NULL,
    "price" DECIMAL(65,30),
    "brokerOrderId" TEXT,
    "clientOrderId" TEXT,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "orders_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notificationPreferences" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "userId" TEXT,
    "type" TEXT,
    "channel" TEXT,
    "isEnabled" BOOLEAN NOT NULL DEFAULT true,
    "eventType" TEXT,
    "deletedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notificationPreferences_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "userFavorites" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "entityType" TEXT,
    "entityId" TEXT,
    "tenantId" TEXT,
    "referenceType" TEXT,
    "referenceId" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "userFavorites_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "tenants_slug_key" ON "tenants"("slug");

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- CreateIndex
CREATE UNIQUE INDEX "roles_code_key" ON "roles"("code");

-- CreateIndex
CREATE UNIQUE INDEX "permissions_code_key" ON "permissions"("code");

-- CreateIndex
CREATE UNIQUE INDEX "user_roles_user_id_role_id_key" ON "user_roles"("user_id", "role_id");

-- CreateIndex
CREATE UNIQUE INDEX "rolePermissions_roleId_permissionId_key" ON "rolePermissions"("roleId", "permissionId");

-- CreateIndex
CREATE UNIQUE INDEX "app_modules_tenant_id_code_key" ON "app_modules"("tenant_id", "code");

-- CreateIndex
CREATE UNIQUE INDEX "platformSettings_tenantId_key_key" ON "platformSettings"("tenantId", "key");

-- CreateIndex
CREATE UNIQUE INDEX "subscriptionPlans_code_key" ON "subscriptionPlans"("code");

-- CreateIndex
CREATE UNIQUE INDEX "tenantSubscriptions_tenantId_key" ON "tenantSubscriptions"("tenantId");

-- CreateIndex
CREATE UNIQUE INDEX "brokerMaster_code_key" ON "brokerMaster"("code");

-- CreateIndex
CREATE UNIQUE INDEX "groupExecutionConfigs_groupId_key" ON "groupExecutionConfigs"("groupId");

-- CreateIndex
CREATE UNIQUE INDEX "brokers_code_key" ON "brokers"("code");

-- CreateIndex
CREATE UNIQUE INDEX "static_ip_servers_public_ipv4_key" ON "static_ip_servers"("public_ipv4");

-- CreateIndex
CREATE UNIQUE INDEX "static_ip_servers_payment_link_id_key" ON "static_ip_servers"("payment_link_id");

-- CreateIndex
CREATE UNIQUE INDEX "static_ip_servers_payment_reference_id_key" ON "static_ip_servers"("payment_reference_id");

-- CreateIndex
CREATE UNIQUE INDEX "static_ip_servers_assigned_broker_account_id_key" ON "static_ip_servers"("assigned_broker_account_id");

-- CreateIndex
CREATE INDEX "static_ip_servers_tenant_id_status_idx" ON "static_ip_servers"("tenant_id", "status");

-- CreateIndex
CREATE UNIQUE INDEX "instruments_exchange_instrumentToken_key" ON "instruments"("exchange", "instrumentToken");

-- CreateIndex
CREATE UNIQUE INDEX "signalExecutionJobs_tenantId_idempotencyKey_key" ON "signalExecutionJobs"("tenantId", "idempotencyKey");

-- CreateIndex
CREATE UNIQUE INDEX "notificationPreferences_tenantId_userId_type_channel_key" ON "notificationPreferences"("tenantId", "userId", "type", "channel");

-- CreateIndex
CREATE UNIQUE INDEX "notificationPreferences_userId_eventType_key" ON "notificationPreferences"("userId", "eventType");

-- CreateIndex
CREATE UNIQUE INDEX "userFavorites_userId_entityType_entityId_key" ON "userFavorites"("userId", "entityType", "entityId");

-- CreateIndex
CREATE UNIQUE INDEX "userFavorites_userId_referenceType_referenceId_key" ON "userFavorites"("userId", "referenceType", "referenceId");

-- AddForeignKey
ALTER TABLE "users" ADD CONSTRAINT "users_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "roles" ADD CONSTRAINT "roles_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "permissions" ADD CONSTRAINT "permissions_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_roles" ADD CONSTRAINT "user_roles_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_roles" ADD CONSTRAINT "user_roles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_roles" ADD CONSTRAINT "user_roles_role_id_fkey" FOREIGN KEY ("role_id") REFERENCES "roles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "userPermissions" ADD CONSTRAINT "userPermissions_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "userPermissions" ADD CONSTRAINT "userPermissions_permissionId_fkey" FOREIGN KEY ("permissionId") REFERENCES "permissions"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "rolePermissions" ADD CONSTRAINT "rolePermissions_roleId_fkey" FOREIGN KEY ("roleId") REFERENCES "roles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "rolePermissions" ADD CONSTRAINT "rolePermissions_permissionId_fkey" FOREIGN KEY ("permissionId") REFERENCES "permissions"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_sessions" ADD CONSTRAINT "user_sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "app_modules" ADD CONSTRAINT "app_modules_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appMenus" ADD CONSTRAINT "appMenus_moduleId_fkey" FOREIGN KEY ("moduleId") REFERENCES "app_modules"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appPages" ADD CONSTRAINT "appPages_moduleId_fkey" FOREIGN KEY ("moduleId") REFERENCES "app_modules"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appComponents" ADD CONSTRAINT "appComponents_pageId_fkey" FOREIGN KEY ("pageId") REFERENCES "appPages"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appForms" ADD CONSTRAINT "appForms_pageId_fkey" FOREIGN KEY ("pageId") REFERENCES "appPages"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appFormFields" ADD CONSTRAINT "appFormFields_formId_fkey" FOREIGN KEY ("formId") REFERENCES "appForms"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "appFormActions" ADD CONSTRAINT "appFormActions_formId_fkey" FOREIGN KEY ("formId") REFERENCES "appForms"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tenantSubscriptions" ADD CONSTRAINT "tenantSubscriptions_planId_fkey" FOREIGN KEY ("planId") REFERENCES "subscriptionPlans"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "subscriptionInvoices" ADD CONSTRAINT "subscriptionInvoices_tenantSubscriptionId_fkey" FOREIGN KEY ("tenantSubscriptionId") REFERENCES "tenantSubscriptions"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "brokers" ADD CONSTRAINT "brokers_tenantId_fkey" FOREIGN KEY ("tenantId") REFERENCES "tenants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "brokerAccounts" ADD CONSTRAINT "brokerAccounts_tenantId_fkey" FOREIGN KEY ("tenantId") REFERENCES "tenants"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "brokerAccounts" ADD CONSTRAINT "brokerAccounts_brokerId_fkey" FOREIGN KEY ("brokerId") REFERENCES "brokers"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "static_ip_servers" ADD CONSTRAINT "static_ip_servers_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "static_ip_servers" ADD CONSTRAINT "static_ip_servers_assigned_broker_account_id_fkey" FOREIGN KEY ("assigned_broker_account_id") REFERENCES "brokerAccounts"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "trading_groups" ADD CONSTRAINT "trading_groups_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "trading_groups" ADD CONSTRAINT "trading_groups_masterAccountId_fkey" FOREIGN KEY ("masterAccountId") REFERENCES "brokerAccounts"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "groupAccounts" ADD CONSTRAINT "groupAccounts_groupId_fkey" FOREIGN KEY ("groupId") REFERENCES "trading_groups"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "groupAccounts" ADD CONSTRAINT "groupAccounts_brokerAccountId_fkey" FOREIGN KEY ("brokerAccountId") REFERENCES "brokerAccounts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "watchlistSymbols" ADD CONSTRAINT "watchlistSymbols_watchlistId_fkey" FOREIGN KEY ("watchlistId") REFERENCES "watchlists"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "watchlistSymbols" ADD CONSTRAINT "watchlistSymbols_instrumentId_fkey" FOREIGN KEY ("instrumentId") REFERENCES "instruments"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tradingSignals" ADD CONSTRAINT "tradingSignals_groupId_fkey" FOREIGN KEY ("groupId") REFERENCES "trading_groups"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "signalExecutionJobs" ADD CONSTRAINT "signalExecutionJobs_signalId_fkey" FOREIGN KEY ("signalId") REFERENCES "tradingSignals"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "signalExecutionJobs" ADD CONSTRAINT "signalExecutionJobs_brokerAccountId_fkey" FOREIGN KEY ("brokerAccountId") REFERENCES "brokerAccounts"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "executionLogs" ADD CONSTRAINT "executionLogs_jobId_fkey" FOREIGN KEY ("jobId") REFERENCES "signalExecutionJobs"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "orders" ADD CONSTRAINT "orders_brokerAccountId_fkey" FOREIGN KEY ("brokerAccountId") REFERENCES "brokerAccounts"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "orders" ADD CONSTRAINT "orders_jobId_fkey" FOREIGN KEY ("jobId") REFERENCES "signalExecutionJobs"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "userFavorites" ADD CONSTRAINT "userFavorites_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

