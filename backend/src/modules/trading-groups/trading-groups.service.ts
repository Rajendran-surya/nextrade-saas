import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class TradingGroupsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.tradingGroups.findMany({
      where: { tenantId, deletedAt: null },
      include: { masterAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, lastLoginAt: true, broker: true } }, groupAccounts: { include: { brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, lastLoginAt: true, broker: true } } } } },
      orderBy: { createdAt: 'desc' },
    });
  }

  async findOne(id: string, tenantId: string) {
    const group = await this.prisma.tradingGroups.findFirst({
      where: { id, tenantId, deletedAt: null },
      include: { masterAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, lastLoginAt: true, broker: true } }, groupAccounts: { include: { brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, lastLoginAt: true, broker: true } } } } },
    });
    if (!group) throw new NotFoundException('Trading group not found');
    return group;
  }

  async create(data: any, tenantId: string, createdBy: string) {
    const name = String(data.name ?? '').trim();
    if (!name) throw new ConflictException('Trading group name is required');
    if (data.masterAccountId) {
      const master = await this.prisma.brokerAccounts.findFirst({ where: { id: data.masterAccountId, tenantId, deletedAt: null } });
      if (!master) throw new NotFoundException('Master broker account not found in this tenant');
    }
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
      data: {
        name,
        description: data.description,
        status: data.status ?? 'ACTIVE',
        masterAccountId: data.masterAccountId,
        maxChildAccounts: data.maxChildAccounts ?? 50,
        tenantId,
        groupCode,
        createdBy,
      },
    });
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    if (data.masterAccountId) {
      const master = await this.prisma.brokerAccounts.findFirst({ where: { id: data.masterAccountId, tenantId, deletedAt: null } });
      if (!master) throw new NotFoundException('Master broker account not found in this tenant');
    }
    return this.prisma.tradingGroups.update({
      where: { id },
      data: {
        ...(data.name !== undefined ? { name: data.name } : {}),
        ...(data.description !== undefined ? { description: data.description } : {}),
        ...(data.status !== undefined ? { status: data.status } : {}),
        ...(data.masterAccountId !== undefined ? { masterAccountId: data.masterAccountId } : {}),
        ...(data.maxChildAccounts !== undefined ? { maxChildAccounts: data.maxChildAccounts } : {}),
        ...(data.isKillSwitched !== undefined ? { isKillSwitched: data.isKillSwitched } : {}),
      },
    });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.tradingGroups.update({ where: { id }, data: { deletedAt: new Date(), status: 'INACTIVE' } });
  }

  async addChildAccount(groupId: string, brokerAccountId: string, tenantId: string, addedBy: string, config?: any) {
    const group = await this.findOne(groupId, tenantId);
    const acct = await this.prisma.brokerAccounts.findFirst({ where: { id: brokerAccountId, tenantId, deletedAt: null } });
    if (!acct) throw new NotFoundException('Broker account not found');
    if (group.masterAccountId && group.masterAccountId === brokerAccountId) {
      throw new ConflictException('The group master account cannot also be added as a child account');
    }
    const masterOfAnotherGroup = await this.prisma.tradingGroups.findFirst({
      where: { tenantId, deletedAt: null, masterAccountId: brokerAccountId, id: { not: groupId } },
      select: { id: true, name: true },
    });
    if (masterOfAnotherGroup) {
      throw new ConflictException(`This broker account is already the master account of ${masterOfAnotherGroup.name}`);
    }

    const count = await this.prisma.groupAccounts.count({ where: { groupId, tenantId, isMaster: false } });
    if (count >= (group.maxChildAccounts ?? 50)) throw new ConflictException('Max child accounts reached');
    const duplicate = await this.prisma.groupAccounts.findFirst({ where: { groupId, brokerAccountId } });
    if (duplicate) throw new ConflictException('Broker account is already linked to this group');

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
      include: { brokerAccount: { select: { id: true, accountName: true, clientId: true, broker: true } } },
    });
  }

  async removeChildAccount(groupAccountId: string, tenantId: string) {
    const ga = await this.prisma.groupAccounts.findFirst({ where: { id: groupAccountId, tenantId } });
    if (!ga) throw new NotFoundException('Group account not found');
    return this.prisma.groupAccounts.delete({ where: { id: groupAccountId } });
  }
}
