import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { TradingGroupsService } from './trading-groups.service';
import { TradingGroupsController } from './trading-groups.controller';

@Module({
  providers: [TradingGroupsService, PrismaService],
  controllers: [TradingGroupsController],
  exports: [TradingGroupsService],
})
export class TradingGroupsModule {}