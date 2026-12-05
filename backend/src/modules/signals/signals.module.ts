import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { ExecutionEngineModule } from '../execution-engine/execution-engine.module';
import { SignalsService } from './signals.service';
import { SignalsController } from './signals.controller';

@Module({
  imports: [ExecutionEngineModule],
  providers: [SignalsService, PrismaService],
  controllers: [SignalsController],
  exports: [SignalsService],
})
export class SignalsModule {}
