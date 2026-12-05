import { Injectable, Logger, OnModuleInit, OnModuleDestroy, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsService } from '../broker-accounts/broker-accounts.service';

const SCRIP_MASTER_URL = 'https://margincalculator.angelone.in/OpenAPI_File/files/OpenAPIScripMaster.json';
const EXCHANGE_MAP: Record<string, string> = { nse_cm: 'NSE', nse: 'NSE', bse_cm: 'BSE', bse: 'BSE', nse_fo: 'NFO', nfo: 'NFO', bse_fo: 'BFO', bfo: 'BFO', mcx_fo: 'MCX', mcx: 'MCX', cds_fo: 'CDS', cds: 'CDS', ncd_fo: 'NCD', ncd: 'NCD', ncdex: 'NCDEX' };

@Injectable()
export class MarketDataService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(MarketDataService.name);
  private dailyImport?: NodeJS.Timeout;

  constructor(private prisma: PrismaService, private brokerAccounts: BrokerAccountsService) {}

  onModuleInit() {
    // Run once after startup, then refresh the official master every 24 hours.
    void this.importScripMaster().catch((error) => this.logger.error('Initial scrip master import failed', error));
    this.dailyImport = setInterval(() => {
      void this.importScripMaster().catch((error) => this.logger.error('Daily scrip master import failed', error));
    }, 24 * 60 * 60 * 1000);
    this.dailyImport.unref?.();
  }

  onModuleDestroy() { if (this.dailyImport) clearInterval(this.dailyImport); }

  async importScripMaster() {
    const response = await fetch(SCRIP_MASTER_URL, { headers: { Accept: 'application/json' } });
    if (!response.ok) throw new Error(`Angel One scrip master download failed: HTTP ${response.status}`);
    const rows: any = await response.json();
    if (!Array.isArray(rows) || rows.length === 0) throw new Error('Angel One returned an empty or invalid scrip master');
    let inserted = 0;
    const batchSize = 1000;
    for (let offset = 0; offset < rows.length; offset += batchSize) {
      const batch = rows.slice(offset, offset + batchSize).flatMap((row: any) => {
        const exchange = EXCHANGE_MAP[String(row.exch_seg ?? '').toLowerCase()];
        const token = String(row.token ?? '').trim();
        const tradingSymbol = String(row.symbol ?? '').trim();
        if (!exchange || !token || !tradingSymbol) return [];
        return [{
          symbol: tradingSymbol,
          tradingSymbol,
          exchange,
          name: String(row.name ?? tradingSymbol),
          instrumentToken: token,
          expiry: row.expiry ? String(row.expiry) : null,
          strike: row.strike && Number(row.strike) >= 0 ? String(Number(row.strike)) : null,
          lotSize: Number.parseInt(row.lotsize ?? '1', 10) || 1,
          instrumentType: row.instrumenttype ? String(row.instrumenttype) : null,
          tickSize: row.tick_size ? String(Number(row.tick_size) / 100) : null,
          source: 'ANGELONE',
          isActive: true,
        }];
      });
      if (batch.length) {
        const result = await this.prisma.instruments.createMany({ data: batch, skipDuplicates: true });
        inserted += result.count;
      }
    }
    this.logger.log(`Scrip master processed ${rows.length} rows; inserted ${inserted} new instruments`);
    return { source: 'Angel One OpenAPI ScripMaster', processed: rows.length, inserted, importedAt: new Date().toISOString() };
  }

  async getImportStatus() {
    const [total, latest] = await Promise.all([
      this.prisma.instruments.count({ where: { source: 'ANGELONE', isActive: true } }),
      this.prisma.instruments.findFirst({ where: { source: 'ANGELONE' }, orderBy: { updatedAt: 'desc' }, select: { updatedAt: true } }),
    ]);
    return { totalInstruments: total, lastUpdatedAt: latest?.updatedAt ?? null, source: 'Angel One' };
  }

  async getQuote(symbol: string, exchange: string, tenantId: string) {
    const instrument = await this.prisma.instruments.findFirst({
      where: { exchange, OR: [{ symbol: { equals: symbol, mode: 'insensitive' } }, { tradingSymbol: { equals: symbol, mode: 'insensitive' } }] },
    });
    if (!instrument) throw new NotFoundException('Instrument not found in the imported scrip master');
    const accounts = await this.prisma.brokerAccounts.findMany({
      where: { tenantId, deletedAt: null, authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED', broker: { code: 'ANGELONE' } },
      orderBy: { lastLoginAt: 'desc' }, take: 1,
    });
    if (!accounts.length) return { symbol: instrument.symbol, exchange, instrument, ltp: null, marketDataStatus: 'BROKER_NOT_CONNECTED' };
    const live = await this.brokerAccounts.getLiveSession(accounts[0].id, tenantId);
    const quotes = await live.adapter.getQuotes(live.session, [`${exchange}|${instrument.tradingSymbol ?? instrument.symbol}|${instrument.instrumentToken}`]);
    const quote = quotes[0];
    return quote ? { ...quote, instrument, marketDataStatus: 'LIVE' } : { symbol: instrument.symbol, exchange, instrument, ltp: null, marketDataStatus: 'UNAVAILABLE' };
  }

  async getCandles(symbol: string, exchange: string, interval: string, tenantId: string) {
    const instrument = await this.prisma.instruments.findFirst({
      where: { exchange, isActive: true, OR: [{ symbol: { equals: symbol, mode: 'insensitive' } }, { tradingSymbol: { equals: symbol, mode: 'insensitive' } }] },
    });
    if (!instrument?.instrumentToken) throw new NotFoundException('Instrument/token not found in imported scrip master');
    const account = await this.prisma.brokerAccounts.findFirst({
      where: { tenantId, deletedAt: null, authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED', broker: { code: 'ANGELONE' } },
      orderBy: { lastLoginAt: 'desc' },
    });
    if (!account) return { candles: [], marketDataStatus: 'BROKER_NOT_CONNECTED' };
    const allowed = ['ONE_MINUTE','THREE_MINUTE','FIVE_MINUTE','TEN_MINUTE','FIFTEEN_MINUTE','THIRTY_MINUTE','ONE_HOUR','ONE_DAY'];
    const selectedInterval = allowed.includes(interval) ? interval : 'FIVE_MINUTE';
    const days = selectedInterval === 'ONE_MINUTE' ? 1 : selectedInterval === 'FIVE_MINUTE' ? 5 : selectedInterval === 'ONE_DAY' ? 180 : 20;
    const to = new Date();
    const from = new Date(to.getTime() - days * 24 * 60 * 60 * 1000);
    const fmt = (date: Date) => {
      const d = new Date(date.getTime() + 330 * 60 * 1000);
      return `${d.getUTCFullYear()}-${String(d.getUTCMonth()+1).padStart(2,'0')}-${String(d.getUTCDate()).padStart(2,'0')} ${String(d.getUTCHours()).padStart(2,'0')}:${String(d.getUTCMinutes()).padStart(2,'0')}`;
    };
    const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
    const candles = await live.adapter.getCandles(live.session, instrument.instrumentToken, exchange, selectedInterval, fmt(from), fmt(to));
    return { symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, interval: selectedInterval, candles, marketDataStatus: 'LIVE_HISTORICAL' };
  }

  async getQuotes(symbols: string[], exchange: string, tenantId: string) {
    const quotes = [];
    for (const symbol of symbols) quotes.push(await this.getQuote(symbol.trim(), exchange, tenantId));
    return quotes;
  }

  async searchInstruments(query: string, exchange?: string) {
    return this.prisma.instruments.findMany({
      where: { isActive: true, ...(exchange ? { exchange } : {}), OR: [
        { symbol: { contains: query, mode: 'insensitive' } },
        { tradingSymbol: { contains: query, mode: 'insensitive' } },
        { name: { contains: query, mode: 'insensitive' } },
      ] },
      take: 50, orderBy: [{ exchange: 'asc' }, { symbol: 'asc' }],
    });
  }
}
