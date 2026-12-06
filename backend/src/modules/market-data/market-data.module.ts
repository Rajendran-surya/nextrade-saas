import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsModule } from '../broker-accounts/broker-accounts.module';
import { MarketDataService } from './market-data.service';
import { MarketDataController } from './market-data.controller';
import { MarketDataGateway } from './market-data.gateway';
import { AuthModule } from '../../auth/auth.module';

@Module({
  imports: [BrokerAccountsModule, AuthModule],
  providers: [MarketDataService, MarketDataGateway, PrismaService],
  controllers: [MarketDataController],
  exports: [MarketDataService],
})
export class MarketDataModule {}