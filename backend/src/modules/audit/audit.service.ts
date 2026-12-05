import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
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
    const auditData = JSON.parse(JSON.stringify({
      ...(oldValues !== undefined ? { oldValues } : {}),
      ...(newValues !== undefined ? { newValues } : {}),
    })) as Prisma.InputJsonObject;
    return this.prisma.auditLogs.create({
      data: {
        tenantId,
        userId,
        action,
        entityType,
        entityId,
        ipAddress,
        userAgent,
        ...(Object.keys(auditData).length ? { data: auditData } : {}),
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
