import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class WatchlistsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string, userId?: string) {
    return this.prisma.watchlists.findMany({
      where: { tenantId, ...(userId ? { userId } : {}), deletedAt: null },
      include: { symbols: { include: { instrument: true }, orderBy: { order: 'asc' } } },
      orderBy: { order: 'asc' },
    });
  }

  async findOne(id: string, tenantId: string) {
    const watchlist = await this.prisma.watchlists.findFirst({
      where: { id, tenantId, deletedAt: null },
      include: { symbols: { include: { instrument: true }, orderBy: { order: 'asc' } } },
    });
    if (!watchlist) throw new NotFoundException('Watchlist not found');
    return watchlist;
  }

  async create(data: any, tenantId: string, userId?: string) {
    return this.prisma.watchlists.create({
      data: {
        name: data.name,
        isDefault: data.isDefault ?? false,
        order: data.order ?? 0,
        tenantId,
        userId,
      },
    });
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.watchlists.update({
      where: { id },
      data: {
        ...(data.name !== undefined ? { name: data.name } : {}),
        ...(data.isDefault !== undefined ? { isDefault: data.isDefault } : {}),
        ...(data.order !== undefined ? { order: data.order } : {}),
      },
    });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.watchlists.update({ where: { id }, data: { deletedAt: new Date() } });
  }

  async addSymbol(watchlistId: string, instrumentId: string, tenantId: string) {
    const wl = await this.findOne(watchlistId, tenantId);
    const instrument = await this.prisma.instruments.findUnique({ where: { id: instrumentId } });
    if (!instrument || !instrument.isActive) throw new NotFoundException('Active instrument not found');
    const duplicate = await this.prisma.watchlistSymbols.findFirst({
      where: { watchlistId, OR: [{ instrumentId }, { symbol: instrument.symbol, exchange: instrument.exchange }] },
    });
    if (duplicate) throw new ConflictException('Instrument already exists in this watchlist');
    const last = await this.prisma.watchlistSymbols.findFirst({
      where: { watchlistId },
      orderBy: { order: 'desc' },
      select: { order: true },
    });
    return this.prisma.watchlistSymbols.create({
      data: { watchlistId: wl.id, instrumentId, tenantId, order: (last?.order ?? 0) + 1 },
      include: { instrument: true },
    });
  }

  async updateSymbol(watchlistId: string, watchlistSymbolId: string, instrumentId: string, tenantId: string) {
    await this.findOne(watchlistId, tenantId);
    const existing = await this.prisma.watchlistSymbols.findFirst({
      where: { id: watchlistSymbolId, watchlistId, tenantId },
    });
    if (!existing) throw new NotFoundException('Watchlist symbol not found');
    const instrument = await this.prisma.instruments.findFirst({
      where: { id: instrumentId, isActive: true },
    });
    if (!instrument) throw new NotFoundException('Active instrument not found');
    const duplicate = await this.prisma.watchlistSymbols.findFirst({
      where: {
        watchlistId,
        id: { not: watchlistSymbolId },
        OR: [{ instrumentId }, { symbol: instrument.symbol, exchange: instrument.exchange }],
      },
    });
    if (duplicate) throw new ConflictException('Instrument already exists in this watchlist');
    return this.prisma.watchlistSymbols.update({
      where: { id: watchlistSymbolId },
      data: { instrumentId, symbol: instrument.symbol, exchange: instrument.exchange, instrumentToken: instrument.instrumentToken },
      include: { instrument: true },
    });
  }

  async removeSymbol(watchlistSymbolId: string, tenantId: string) {
    const symbol = await this.prisma.watchlistSymbols.findFirst({
      where: { id: watchlistSymbolId, tenantId, watchlist: { tenantId } },
    });
    if (!symbol) throw new NotFoundException('Watchlist symbol not found');
    return this.prisma.watchlistSymbols.delete({ where: { id: watchlistSymbolId } });
  }
}
