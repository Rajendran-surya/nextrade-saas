import { Global, Module } from '@nestjs/common';
import { PrismaService } from '../database/prisma.service';
import { PermissionsGuard } from '../guards/permissions.guard';

@Global()
@Module({
  providers: [PrismaService, PermissionsGuard],
  exports: [PrismaService, PermissionsGuard],
})
export class SecurityModule {}
