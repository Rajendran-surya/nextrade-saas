import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { ExecutionsService } from './executions.service';
import { ExecutionsController } from './executions.controller';

@Module({
  providers: [ExecutionsService, PrismaService],
  controllers: [ExecutionsController],
  exports: [ExecutionsService],
})
export class ExecutionsModule {}