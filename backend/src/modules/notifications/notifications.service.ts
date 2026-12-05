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

  async upsert(data: any, tenantId: string, userId: string) {
    if (!data.eventType) throw new NotFoundException('Notification event type is required');
    return this.prisma.notificationPreferences.upsert({
      where: { userId_eventType: { userId, eventType: data.eventType } },
      update: {
        tenantId,
        ...(data.type !== undefined ? { type: data.type } : {}),
        ...(data.channel !== undefined ? { channel: data.channel } : {}),
        ...(data.isEnabled !== undefined ? { isEnabled: Boolean(data.isEnabled) } : {}),
        deletedAt: null,
      },
      create: {
        tenantId, userId, eventType: data.eventType,
        type: data.type ?? data.eventType,
        channel: data.channel ?? 'IN_APP',
        isEnabled: data.isEnabled ?? true,
      },
    });
  }

  remove(id: string) {
    return this.prisma.notificationPreferences.delete({ where: { id } });
  }
}