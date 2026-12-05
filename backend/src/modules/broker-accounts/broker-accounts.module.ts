import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokersModule } from '../brokers/brokers.module';
import { BrokerAccountsService } from './broker-accounts.service';
import { BrokerAccountsController } from './broker-accounts.controller';

@Module({
  imports: [BrokersModule],
  providers: [BrokerAccountsService, PrismaService],
  controllers: [BrokerAccountsController],
  exports: [BrokerAccountsService],
})
export class BrokerAccountsModule {}