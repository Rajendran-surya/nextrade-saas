import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { ModulesService } from './modules.service';
import { ModulesController } from './modules.controller';

@Module({
  providers: [ModulesService, PrismaService],
  controllers: [ModulesController],
  exports: [ModulesService],
})
export class ModulesModule {}