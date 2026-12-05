import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';

@Injectable()
export class MarketDataService {
  constructor(private prisma: PrismaService) {}

  async getQuote(symbol: string, exchange: string) {
    const instrument = await this.prisma.instruments.findFirst({
      where: { symbol, exchange },
    });
    return { symbol, exchange, ltp: null, bid: null, ask: null, change: 0, changePercent: 0, instrument };
  }

  async getQuotes(symbols: string[]) {
    return symbols.map((s) => ({ symbol: s, ltp: null }));
  }

  async searchInstruments(query: string, exchange?: string) {
    return this.prisma.instruments.findMany({
      where: {
        ...(exchange ? { exchange } : {}),
        OR: [{ symbol: { contains: query } }, { name: { contains: query } }],
      },
      take: 20,
    });
  }
}