import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class SettingsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId?: string) {
    return this.prisma.platformSettings.findMany({
      where: tenantId ? { tenantId } : { tenantId: null },
      orderBy: { key: 'asc' },
    });
  }

  findOne(id: string) {
    return this.prisma.platformSettings.findUnique({ where: { id } });
  }

  async upsert(tenantId: string | undefined, key: string, value: any) {
    return this.prisma.platformSettings.upsert({
      where: { tenantId_key: { tenantId: tenantId ?? null, key } },
      update: { value, version: { increment: 1 } },
      create: { tenantId, key, value },
    });
  }

  remove(id: string) {
    return this.prisma.platformSettings.delete({ where: { id } });
  }
}