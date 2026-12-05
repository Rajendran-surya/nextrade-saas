import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class SettingsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId?: string) {
    return this.prisma.platformSettings.findMany({
      where: { tenantId: tenantId ?? null, deletedAt: null },
      orderBy: { key: 'asc' },
    });
  }

  async findOne(id: string, tenantId?: string) {
    const setting = await this.prisma.platformSettings.findFirst({
      where: { id, tenantId: tenantId ?? null, deletedAt: null },
    });
    if (!setting) throw new NotFoundException('Setting not found');
    return setting;
  }

  async upsert(tenantId: string | undefined, key: string, value: any) {
    if (!key?.trim()) throw new BadRequestException('Setting key is required');
    return this.prisma.platformSettings.upsert({
      where: { tenantId_key: { tenantId: tenantId ?? null, key: key.trim() } },
      update: { value: typeof value === 'string' ? value : JSON.stringify(value), deletedAt: null },
      create: {
        tenantId: tenantId ?? null,
        key: key.trim(),
        value: typeof value === 'string' ? value : JSON.stringify(value),
      },
    });
  }

  async remove(id: string, tenantId?: string) {
    await this.findOne(id, tenantId);
    return this.prisma.platformSettings.update({
      where: { id },
      data: { deletedAt: new Date() },
    });
  }
}
