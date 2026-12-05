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

  findOne(id: string) {
    return this.prisma.watchlists.findUnique({ where: { id }, include: { symbols: { include: { instrument: true } } } });
  }

  async create(data: any, tenantId: string, userId?: string) {
    return this.prisma.watchlists.create({ data: { ...data, tenantId, userId } });
  }

  async update(id: string, data: any) {
    return this.prisma.watchlists.update({ where: { id }, data });
  }

  remove(id: string) {
    return this.prisma.watchlists.update({ where: { id }, data: { deletedAt: new Date() } });
  }

  async addSymbol(watchlistId: string, instrumentId: string, tenantId: string) {
    const wl = await this.prisma.watchlists.findUnique({ where: { id: watchlistId } });
    if (!wl || wl.tenantId !== tenantId) throw new NotFoundException('Watchlist not found');
    const last = await this.prisma.watchlistSymbols.findFirst({
      where: { watchlistId },
      orderBy: { order: 'desc' },
      select: { order: true },
    });
    return this.prisma.watchlistSymbols.create({
      data: { watchlistId, instrumentId, tenantId, order: (last?.order ?? 0) + 1 },
      include: { instrument: true },
    });
  }

  removeSymbol(watchlistSymbolId: string, tenantId: string) {
    return this.prisma.watchlistSymbols.delete({ where: { id: watchlistSymbolId } });
  }
}