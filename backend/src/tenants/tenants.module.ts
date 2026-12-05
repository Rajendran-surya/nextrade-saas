import { Module } from '@nestjs/common';
import { PrismaService } from '../database/prisma.service';
import { TenantsService } from './tenants.service';
import { TenantsController } from './tenants.controller';

@Module({
  providers: [TenantsService, PrismaService],
  controllers: [TenantsController],
  exports: [TenantsService],
})
export class TenantsModule {}