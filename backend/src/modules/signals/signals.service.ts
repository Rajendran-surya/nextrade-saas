import { Injectable, NotFoundException, ForbiddenException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { ExecutionEngineService } from '../execution-engine/execution-engine.service';
import { v4 as uuidv4 } from 'uuid';

@Injectable()
export class SignalsService {
  constructor(
    private prisma: PrismaService,
    private executionEngine: ExecutionEngineService,
  ) {}

  async createSignal(data: any, tenantId: string, userId: string) {
    const groupId = String(data.groupId ?? '').trim();
    const symbol = String(data.symbol ?? '').trim().toUpperCase();
    const transactionType = String(data.transactionType ?? '').trim().toUpperCase();
    const quantity = Number(data.quantity);
    const orderType = String(data.orderType ?? 'MARKET').trim().toUpperCase();
    const price = data.price === undefined || data.price === null || data.price === ''
      ? undefined
      : Number(data.price);

    if (!groupId) throw new BadRequestException('Trading group is required');
    if (!symbol) throw new BadRequestException('Symbol is required');
    if (!['BUY', 'SELL'].includes(transactionType)) {
      throw new BadRequestException('Transaction type must be BUY or SELL');
    }
    if (!Number.isInteger(quantity) || quantity <= 0) {
      throw new BadRequestException('Quantity must be a positive whole number');
    }
    if (!['MARKET', 'LIMIT'].includes(orderType)) {
      throw new BadRequestException('Order type must be MARKET or LIMIT');
    }
    if (price !== undefined && (!Number.isFinite(price) || price <= 0)) {
      throw new BadRequestException('Price must be a positive number');
    }
    if (orderType === 'LIMIT' && price === undefined) {
      throw new BadRequestException('A limit price is required for LIMIT orders');
    }

    const group = await this.prisma.tradingGroups.findUnique({
      where: { id: groupId },
      include: { groupAccounts: { include: { brokerAccount: true } } },
    });
    if (!group || group.tenantId !== tenantId) throw new NotFoundException('Group not found');
    if (group.status !== 'ACTIVE') throw new ForbiddenException('Group not active');
    if (group.isKillSwitched) throw new ForbiddenException('Group is kill-switched');

    const execConfig = await this.prisma.groupExecutionConfigs.findUnique({
      where: { groupId },
    });
    const executeOnMaster = execConfig?.executeOnMaster ?? false;
    const eligibleAccounts = group.groupAccounts.filter(
      (account) => account.isEnabled && !account.isKillSwitched &&
        (executeOnMaster || !account.isMaster),
    );
    if (eligibleAccounts.length === 0) {
      throw new BadRequestException('This group has no eligible child accounts for execution');
    }

    const signal = await this.prisma.tradingSignals.create({
      data: {
        tenantId,
        groupId,
        createdById: userId,
        signalCode: `SIG-${Date.now()}`,
        symbol,
        exchange: String(data.exchange ?? 'NSE').trim().toUpperCase(),
        transactionType,
        quantity,
        ...(price !== undefined ? { price } : {}),
        orderType,
        productType: data.productType,
        status: 'PENDING',
        idempotencyKey: uuidv4(),
        totalAccounts: eligibleAccounts.length,
      },
    });

    try {
      const distribution = await this.executionEngine.distributeSignal(signal.id);
      return this.prisma.tradingSignals.update({
        where: { id: signal.id },
        data: {
          status: distribution.jobsCreated > 0 ? 'QUEUED' : 'PENDING',
          totalAccounts: distribution.jobsCreated,
        },
      });
    } catch (error) {
      await this.prisma.tradingSignals.update({
        where: { id: signal.id },
        data: { status: 'FAILED' },
      });
      throw error;
    }
  }

  findAll(tenantId: string, groupId?: string) {
    return this.prisma.tradingSignals.findMany({
      where: { tenantId, ...(groupId ? { groupId } : {}) },
      include: {
        executionJobs: {
          select: {
            id: true, status: true, brokerAccountId: true,
            brokerAccount: { select: { accountName: true, clientId: true } },
          },
        },
      },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }

  async findOne(id: string, tenantId: string) {
    const signal = await this.prisma.tradingSignals.findFirst({
      where: { id, tenantId },
      include: { executionJobs: { include: { orders: true } } },
    });
    if (!signal) throw new NotFoundException('Signal not found');
    return signal;
  }
}
