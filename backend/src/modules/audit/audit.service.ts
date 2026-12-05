import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class AuditService {
  constructor(private prisma: PrismaService) {}

  log(tenantId: string | undefined, userId: string | undefined, action: string, entityType: string, entityId: string | undefined, oldValues: any, newValues: any, ipAddress: string, userAgent: string) {
    return this.prisma.auditLogs.create({
      data: { tenantId, userId, action, entityType, entityId, oldValues, newValues, ipAddress, userAgent },
    });
  }

  findAll(tenantId?: string) {
    return this.prisma.auditLogs.findMany({
      where: tenantId ? { tenantId } : {},
      orderBy: { createdAt: 'desc' },
      take: 500,
    });
  }
}