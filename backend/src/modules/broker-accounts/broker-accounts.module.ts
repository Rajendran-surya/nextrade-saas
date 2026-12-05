import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsService } from './broker-accounts.service';
import { BrokerAccountsController } from './broker-accounts.controller';

@Module({
  providers: [BrokerAccountsService, PrismaService],
  controllers: [BrokerAccountsController],
  exports: [BrokerAccountsService],
})
export class BrokerAccountsModule {}