import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { MarketDataService } from './market-data.service';
import { MarketDataController } from './market-data.controller';

@Module({
  providers: [MarketDataService, PrismaService],
  controllers: [MarketDataController],
  exports: [MarketDataService],
})
export class MarketDataModule {}