import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { ExecutionEngineService } from './execution-engine.service';

@Module({
  providers: [ExecutionEngineService, PrismaService],
  exports: [ExecutionEngineService],
})
export class ExecutionEngineModule {}