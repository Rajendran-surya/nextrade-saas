import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

type PaperOrderInput = {
  symbol: string;
  exchange?: string;
  side: string;
  quantity: number;
  price: number;
};

@Injectable()
export class ExecutionsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.signalExecutionJobs.findMany({
      where: { tenantId },
      include: { signal: true, brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  async findOne(id: string, tenantId: string) {
    const job = await this.prisma.signalExecutionJobs.findFirst({
      where: { id, tenantId },
      include: { signal: true, brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } }, executionLogs: true },
    });
    if (!job) throw new NotFoundException('Execution not found');
    return job;
  }

  async updateStatus(id: string, status: string, tenantId: string) {
    const job = await this.findOne(id, tenantId);
    const allowed = ['PENDING', 'PROCESSING', 'COMPLETED', 'FAILED', 'CANCELLED'];
    if (!allowed.includes(status)) throw new BadRequestException('Invalid execution status');
    return this.prisma.signalExecutionJobs.update({ where: { id: job.id }, data: { status } });
  }

  async addExecutionLog(signalId: string, executionJobId: string, tenantId: string, level: string, message: string, details: any) {
    return this.prisma.executionLogs.create({ data: { tenantId, signalId, executionJobId, level, message, details } });
  }

  async placePaperOrder(input: PaperOrderInput, tenantId: string, userId: string) {
    const symbol = String(input.symbol ?? '').trim().toUpperCase();
    const side = String(input.side ?? '').trim().toUpperCase();
    const quantity = Number(input.quantity);
    const price = Number(input.price);
    if (!symbol) throw new BadRequestException('Symbol is required');
    if (!['BUY', 'SELL'].includes(side)) throw new BadRequestException('Side must be BUY or SELL');
    if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Quantity must be a positive whole number');
    if (!Number.isFinite(price) || price <= 0) throw new BadRequestException('A positive paper execution price is required');

    if (side === 'SELL') {
      const current = await this.calculatePositions(tenantId);
      const position = current.find((item) => item.symbol === symbol && item.exchange === (input.exchange || 'NSE'));
      if (!position || position.quantity < quantity) {
        throw new BadRequestException('Insufficient paper position to sell');
      }
    }

    return this.prisma.orders.create({
      data: {
        tenantId,
        userId,
        symbol,
        exchange: input.exchange || 'NSE',
        side,
        quantity,
        price,
        status: 'PAPER_FILLED',
      },
    });
  }

  async getOrders(tenantId: string) {
    return this.prisma.orders.findMany({
      where: { tenantId },
      include: { brokerAccount: { select: { id: true, accountName: true, clientId: true, accountStatus: true, authStatus: true, connectionStatus: true, broker: { select: { id: true, code: true, name: true, displayName: true } } } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
  }

  private async calculatePositions(tenantId: string) {
    const orders = await this.prisma.orders.findMany({
      where: { tenantId, status: 'PAPER_FILLED' },
      orderBy: { createdAt: 'asc' },
    });
    const positions = new Map<string, { symbol: string; exchange: string; quantity: number; averagePrice: number; realizedPnl: number }>();
    for (const order of orders) {
      const exchange = order.exchange || 'NSE';
      const key = exchange + ':' + order.symbol;
      const current = positions.get(key) ?? { symbol: order.symbol, exchange, quantity: 0, averagePrice: 0, realizedPnl: 0 };
      const price = Number(order.price ?? 0);
      if (order.side.toUpperCase() === 'BUY') {
        const totalCost = current.averagePrice * current.quantity + price * order.quantity;
        current.quantity += order.quantity;
        current.averagePrice = current.quantity > 0 ? totalCost / current.quantity : 0;
      } else if (order.side.toUpperCase() === 'SELL') {
        const sold = Math.min(order.quantity, current.quantity);
        current.realizedPnl += (price - current.averagePrice) * sold;
        current.quantity -= sold;
        if (current.quantity === 0) current.averagePrice = 0;
      }
      positions.set(key, current);
    }
    return Array.from(positions.values());
  }

  async getPositions(tenantId: string) {
    return (await this.calculatePositions(tenantId)).filter((position) => position.quantity > 0);
  }

  async getPnl(tenantId: string) {
    const positions = await this.calculatePositions(tenantId);
    return {
      realizedPnl: positions.reduce((sum, position) => sum + position.realizedPnl, 0),
      openPositions: positions.filter((position) => position.quantity > 0).map((position) => ({
        symbol: position.symbol,
        exchange: position.exchange,
        quantity: position.quantity,
        averagePrice: Number(position.averagePrice.toFixed(4)),
      })),
      mode: 'PAPER',
    };
  }
}
