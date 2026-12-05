import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { SignalsService } from './signals.service';
import { SignalsController } from './signals.controller';

@Module({
  providers: [SignalsService, PrismaService],
  controllers: [SignalsController],
  exports: [SignalsService],
})
export class SignalsModule {}