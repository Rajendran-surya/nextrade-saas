import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class TradingGroupsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.tradingGroups.findMany({
      where: { tenantId, deletedAt: null },
      include: { masterAccount: true, groupAccounts: { include: { brokerAccount: true } } },
      orderBy: { createdAt: 'desc' },
    });
  }

  findOne(id: string) {
    return this.prisma.tradingGroups.findUnique({ where: { id }, include: { masterAccount: true, groupAccounts: { include: { brokerAccount: true } } } });
  }

  async create(data: any, tenantId: string, createdBy: string) {
    const last = await this.prisma.tradingGroups.findFirst({
      where: { tenantId },
      orderBy: { createdAt: 'desc' },
      select: { groupCode: true },
    });
    let next = 1;
    if (last?.groupCode) {
      const m = last.groupCode.match(/GRP-(\d+)/);
      if (m) next = parseInt(m[1], 10) + 1;
    }
    const groupCode = `GRP-${String(next).padStart(6, '0')}`;
    return this.prisma.tradingGroups.create({
      data: { ...data, tenantId, groupCode, createdBy },
    });
  }

  async update(id: string, data: any) {
    return this.prisma.tradingGroups.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.tradingGroups.update({ where: { id }, data: { deletedAt: new Date(), status: 'INACTIVE' } });
  }

  async addChildAccount(groupId: string, brokerAccountId: string, tenantId: string, addedBy: string, config?: any) {
    const group = await this.prisma.tradingGroups.findUnique({ where: { id: groupId } });
    if (!group || group.tenantId !== tenantId) throw new NotFoundException('Group not found');
    const acct = await this.prisma.brokerAccounts.findUnique({ where: { id: brokerAccountId } });
    if (!acct || acct.tenantId !== tenantId) throw new NotFoundException('Broker account not found');

    const count = await this.prisma.groupAccounts.count({ where: { groupId } });
    if (count >= (group.maxChildAccounts ?? 50)) throw new ConflictException('Max child accounts reached');

    return this.prisma.groupAccounts.create({
      data: {
        groupId,
        brokerAccountId,
        tenantId,
        isMaster: false,
        quantityMultiplier: config?.quantityMultiplier ?? 1,
        fixedQuantity: config?.fixedQuantity,
        productType: config?.productType,
        orderType: config?.orderType,
        riskLimitPerOrder: config?.riskLimitPerOrder,
        riskLimitDaily: config?.riskLimitDaily,
        addedBy,
      },
      include: { brokerAccount: true },
    });
  }

  async removeChildAccount(groupAccountId: string, tenantId: string) {
    const ga = await this.prisma.groupAccounts.findUnique({ where: { id: groupAccountId } });
    if (!ga || ga.tenantId !== tenantId) throw new NotFoundException('Group account not found');
    return this.prisma.groupAccounts.delete({ where: { id: groupAccountId } });
  }
}