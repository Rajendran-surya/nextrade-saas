import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class SubscriptionsService {
  constructor(private prisma: PrismaService) {}

  findPlans() {
    return this.prisma.subscriptionPlans.findMany({ where: { isEnabled: true }, orderBy: { monthlyPrice: 'asc' } });
  }

  findPlan(id: string) {
    return this.prisma.subscriptionPlans.findUnique({ where: { id } });
  }

  async createPlan(data: any) {
    const existing = await this.prisma.subscriptionPlans.findUnique({ where: { code: data.code } });
    if (existing) throw new ConflictException('Plan code already exists');
    return this.prisma.subscriptionPlans.create({ data });
  }

  updatePlan(id: string, data: any) {
    return this.prisma.subscriptionPlans.update({ where: { id }, data });
  }

  findTenantSubscription(tenantId: string) {
    return this.prisma.tenantSubscriptions.findUnique({ where: { tenantId }, include: { plan: true, invoices: true } });
  }

  async assignPlan(tenantId: string, planId: string) {
    const existing = await this.prisma.tenantSubscriptions.findUnique({ where: { tenantId } });
    if (existing) throw new ConflictException('Tenant already has a subscription; use the change-plan action');
    const plan = await this.prisma.subscriptionPlans.findFirst({ where: { id: planId, isEnabled: true } });
    if (!plan) throw new NotFoundException('Active subscription plan not found');
    return this.prisma.tenantSubscriptions.create({ data: { tenantId, planId } });
  }

  async setTenantPlan(tenantId: string, planId: string) {
    const plan = await this.prisma.subscriptionPlans.findFirst({ where: { id: planId, isEnabled: true } });
    if (!plan) throw new NotFoundException('Active subscription plan not found');
    return this.prisma.tenantSubscriptions.upsert({
      where: { tenantId },
      update: { planId, status: 'ACTIVE', startDate: new Date(), endDate: null },
      create: { tenantId, planId, status: 'ACTIVE' },
      include: { plan: true },
    });
  }
}