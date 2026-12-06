import { Module } from '@nestjs/common';
import { APP_INTERCEPTOR } from '@nestjs/core';
import { ConfigModule } from '@nestjs/config';
import { SecurityModule } from './security/security.module';
import { ThrottlerModule } from '@nestjs/throttler';
import { PrismaService } from './database/prisma.service';
import { AuditInterceptor } from './interceptors/audit.interceptor';
import { AuthModule } from './auth/auth.module';
import { TenantsModule } from './tenants/tenants.module';
import { UsersModule } from './modules/users/users.module';
import { RolesModule } from './modules/roles/roles.module';
import { ModulesModule } from './modules/modules/modules.module';
import { MenusModule } from './modules/menus/menus.module';
import { PagesModule } from './modules/pages/pages.module';
import { FormsModule } from './modules/forms/forms.module';
import { SettingsModule } from './modules/settings/settings.module';
import { SubscriptionsModule } from './modules/subscriptions/subscriptions.module';
import { AuditModule } from './modules/audit/audit.module';
import { BrokerAccountsModule } from './modules/broker-accounts/broker-accounts.module';
import { StaticIpModule } from './modules/static-ip/static-ip.module';
import { TradingGroupsModule } from './modules/trading-groups/trading-groups.module';
import { WatchlistsModule } from './modules/watchlists/watchlists.module';
import { BrokersModule } from './modules/brokers/brokers.module';
import { MarketDataModule } from './modules/market-data/market-data.module';
import { SignalsModule } from './modules/signals/signals.module';
import { ExecutionsModule } from './modules/executions/executions.module';
import { ExecutionEngineModule } from './modules/execution-engine/execution-engine.module';
import { NotificationsModule } from './modules/notifications/notifications.module';
import { FavoritesModule } from './modules/favorites/favorites.module';
import { HealthController } from './modules/health.controller';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, envFilePath: '.env' }),
    SecurityModule,
    ThrottlerModule.forRoot([
      { ttl: 60000, limit: 100, ignoreUserAgents: [/bot|crawl|spider/i] },
    ]),
    AuthModule,
    TenantsModule,
    UsersModule,
    RolesModule,
    ModulesModule,
    MenusModule,
    PagesModule,
    FormsModule,
    SettingsModule,
    SubscriptionsModule,
    AuditModule,
    BrokerAccountsModule,
    StaticIpModule,
    TradingGroupsModule,
    WatchlistsModule,
    BrokersModule,
    MarketDataModule,
    SignalsModule,
    ExecutionsModule,
    ExecutionEngineModule,
    NotificationsModule,
    FavoritesModule,
  ],
  controllers: [HealthController],
  providers: [PrismaService, { provide: APP_INTERCEPTOR, useClass: AuditInterceptor }],
})
export class AppModule {}