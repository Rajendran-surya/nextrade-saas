import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class AuditService {
  constructor(private prisma: PrismaService) {}

  log(
    tenantId: string | undefined,
    userId: string | undefined,
    action: string,
    entityType: string,
    entityId: string | undefined,
    oldValues?: unknown,
    newValues?: unknown,
    ipAddress?: string,
    userAgent?: string,
  ) {
    const data = {
      ...(oldValues !== undefined ? { oldValues } : {}),
      ...(newValues !== undefined ? { newValues } : {}),
    };
    return this.prisma.auditLogs.create({
      data: {
        tenantId,
        userId,
        action,
        entityType,
        entityId,
        ipAddress,
        userAgent,
        ...(Object.keys(data).length ? { data } : {}),
      },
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
