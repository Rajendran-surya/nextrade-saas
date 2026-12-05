import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsModule } from '../broker-accounts/broker-accounts.module';
import { ExecutionsService } from './executions.service';
import { ExecutionsController } from './executions.controller';

@Module({
  imports: [BrokerAccountsModule],
  providers: [ExecutionsService, PrismaService],
  controllers: [ExecutionsController],
  exports: [ExecutionsService],
})
export class ExecutionsModule {}