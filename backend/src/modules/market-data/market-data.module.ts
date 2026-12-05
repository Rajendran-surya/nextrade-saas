import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsModule } from '../broker-accounts/broker-accounts.module';
import { MarketDataService } from './market-data.service';
import { MarketDataController } from './market-data.controller';

@Module({
  imports: [BrokerAccountsModule],
  providers: [MarketDataService, PrismaService],
  controllers: [MarketDataController],
  exports: [MarketDataService],
})
export class MarketDataModule {}