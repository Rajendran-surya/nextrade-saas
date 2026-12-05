import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class ExecutionsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.signalExecutionJobs.findMany({
      where: { tenantId },
      include: { signal: true, brokerAccount: { include: { broker: true } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  findOne(id: string) {
    return this.prisma.signalExecutionJobs.findUnique({ where: { id }, include: { signal: true, brokerAccount: { include: { broker: true } }, executionLogs: true } });
  }

  async updateStatus(id: string, status: string, data: any) {
    return this.prisma.signalExecutionJobs.update({ where: { id }, data: { status, ...data } });
  }

  async addExecutionLog(signalId: string, executionJobId: string, tenantId: string, level: string, message: string, details: any) {
    return this.prisma.executionLogs.create({ data: { tenantId, signalId, executionJobId, level, message, details } });
  }

  async getOrders(tenantId: string) {
    return this.prisma.orders.findMany({
      where: { tenantId },
      include: { brokerAccount: { include: { broker: true } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }
}