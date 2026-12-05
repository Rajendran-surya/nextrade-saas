import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class NotificationsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string, userId?: string) {
    return this.prisma.notificationPreferences.findMany({
      where: { tenantId, ...(userId ? { userId } : {}), deletedAt: null },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  findOne(id: string) {
    return this.prisma.notificationPreferences.findUnique({ where: { id } });
  }

  async upsert(data: any, tenantId: string, userId?: string) {
    return this.prisma.notificationPreferences.upsert({
      where: { userId_eventType: { userId: userId ?? '', eventType: data.eventType } },
      update: { ...data, tenantId },
      create: { ...data, tenantId, userId: userId ?? '', eventType: data.eventType },
    });
  }

  remove(id: string) {
    return this.prisma.notificationPreferences.delete({ where: { id } });
  }
}