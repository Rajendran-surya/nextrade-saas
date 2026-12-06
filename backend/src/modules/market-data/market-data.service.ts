import { Injectable, Logger, OnModuleInit, OnModuleDestroy, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAccountsService } from '../broker-accounts/broker-accounts.service';

const SCRIP_MASTER_URL = 'https://margincalculator.angelone.in/OpenAPI_File/files/OpenAPIScripMaster.json';
const EXCHANGE_MAP: Record<string, string> = { nse_cm: 'NSE', nse: 'NSE', bse_cm: 'BSE', bse: 'BSE', nse_fo: 'NFO', nfo: 'NFO', bse_fo: 'BFO', bfo: 'BFO', mcx_fo: 'MCX', mcx: 'MCX', cds_fo: 'CDS', cds: 'CDS', ncd_fo: 'NCD', ncd: 'NCD', ncdex: 'NCDEX' };

@Injectable()
export class MarketDataService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(MarketDataService.name);
  private dailyImport?: NodeJS.Timeout;
  private lastScheduledImportDay: string | null = null;
  private importing = false;
  private lastImportResult: Record<string, unknown> | null = null;
  private lastImportError: string | null = null;

  constructor(private prisma: PrismaService, private brokerAccounts: BrokerAccountsService) {}

  private indiaClock() {
    const parts = new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(new Date());
    const value = (type: string) => parts.find((part) => part.type === type)?.value ?? '';
    return { day: `${value('year')}-${value('month')}-${value('day')}`, hour: Number(value('hour')), minute: Number(value('minute')) };
  }

  onModuleInit() {
    // Keep the database populated immediately, then refresh at 08:35 Asia/Kolkata every day.
    const clock = this.indiaClock();
    if (clock.hour > 8 || (clock.hour === 8 && clock.minute >= 35)) this.lastScheduledImportDay = clock.day;
    void this.importScripMaster().catch((error) => this.logger.error('Initial scrip master import failed', error));
    this.dailyImport = setInterval(() => {
      const now = this.indiaClock();
      if (now.hour === 8 && now.minute >= 35 && this.lastScheduledImportDay !== now.day && !this.importing) {
        void this.importScripMaster().then(() => { this.lastScheduledImportDay = now.day; })
          .catch((error) => this.logger.error('Scheduled scrip master import failed; it will retry shortly', error));
      }
    }, 30 * 1000);
    this.dailyImport.unref?.();
  }

  onModuleDestroy() { if (this.dailyImport) clearInterval(this.dailyImport); }

  async importScripMaster() {
    if (this.importing) throw new Error('Scrip master import is already running');
    this.importing = true;
    try {
      const response = await fetch(SCRIP_MASTER_URL, { headers: { Accept: 'application/json' } });
      if (!response.ok) throw new Error(`Angel One scrip master download failed: HTTP ${response.status}`);
      const rows: any = await response.json();
      if (!Array.isArray(rows) || rows.length < 1000) throw new Error(`Angel One returned an invalid/incomplete scrip master (${Array.isArray(rows) ? rows.length : 0} rows)`);

      const columns = ['symbol', 'exchange', 'name', 'instrumentToken', 'expiry', 'strike', 'lotSize', 'instrumentType', 'tickSize', 'tradingSymbol', 'source', 'updatedAt', 'isActive'];
      const batchSize = 1000;
      let processed = 0;
      let skipped = 0;
      for (let offset = 0; offset < rows.length; offset += batchSize) {
        const batch = rows.slice(offset, offset + batchSize).flatMap((row: any) => {
          const exchange = EXCHANGE_MAP[String(row.exch_seg ?? '').toLowerCase()];
          const token = String(row.token ?? '').trim();
          const tradingSymbol = String(row.symbol ?? '').trim();
          if (!exchange || !token || !tradingSymbol) { skipped++; return []; }
          const strikeNumber = Number(row.strike);
          const lotSize = Number.parseInt(String(row.lotsize ?? '1'), 10);
          const tickSize = Number(row.tick_size);
          return [{
            symbol: tradingSymbol, exchange, name: String(row.name ?? tradingSymbol),
            instrumentToken: token, expiry: row.expiry ? String(row.expiry) : null,
            strike: Number.isFinite(strikeNumber) && strikeNumber >= 0 ? String(strikeNumber) : null,
            lotSize: Number.isFinite(lotSize) && lotSize > 0 ? lotSize : 1,
            instrumentType: row.instrumenttype ? String(row.instrumenttype) : null,
            tickSize: Number.isFinite(tickSize) ? String(tickSize / 100) : null,
            tradingSymbol, source: 'ANGELONE', updatedAt: new Date(), isActive: true,
          }];
        });
        if (!batch.length) continue;

        // Upsert by exchange + token: new contracts are inserted and existing rows are refreshed.
        const values: unknown[] = [];
        const valueSql = batch.map((item: any) => {
          const rowValues = columns.map((column) => item[column]);
          const placeholders = rowValues.map((value) => {
            values.push(value);
            return `$${values.length}`;
          });
          return `(${placeholders.join(', ')})`;
        }).join(', ');
        const updates = columns.filter((column) => !['exchange', 'instrumentToken'].includes(column))
          .map((column) => `"${column}" = EXCLUDED."${column}"`).join(', ');
        const sql = `INSERT INTO "instruments" (${columns.map((column) => `"${column}"`).join(', ')}) VALUES ${valueSql} ON CONFLICT ("exchange", "instrumentToken") DO UPDATE SET ${updates}`;
        await this.prisma.$executeRawUnsafe(sql, ...values);
        processed += batch.length;
      }

      const result = {
        source: 'Angel One OpenAPI ScripMaster', downloaded: rows.length,
        processed, skipped, importedAt: new Date().toISOString(),
      };
      this.lastImportResult = result;
      this.lastImportError = null;
      this.logger.log(`Scrip master refreshed: downloaded ${rows.length}, upserted ${processed}, skipped ${skipped}`);
      return result;
    } catch (error: any) {
      this.lastImportError = error?.message ?? String(error);
      throw error;
    } finally {
      this.importing = false;
    }
  }

  async getImportStatus() {
    const [total, latest] = await Promise.all([
      this.prisma.instruments.count({ where: { source: 'ANGELONE', isActive: true } }),
      this.prisma.instruments.findFirst({ where: { source: 'ANGELONE' }, orderBy: { updatedAt: 'desc' }, select: { updatedAt: true } }),
    ]);
    return {
      totalInstruments: total, lastUpdatedAt: latest?.updatedAt ?? null, source: 'Angel One',
      schedule: 'Daily at 08:35 Asia/Kolkata', importing: this.importing,
      lastImport: this.lastImportResult, lastError: this.lastImportError,
    };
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
    const terms = query.trim().split(/\s+/).filter(Boolean).slice(0, 5);
    if (!terms.length) return [];
    const numericStrike = Number(query.trim());
    const where: any = {
      isActive: true,
      ...(exchange ? { exchange: exchange.toUpperCase() } : {}),
      AND: terms.map((term) => ({
        OR: [
          { symbol: { contains: term, mode: 'insensitive' } },
          { tradingSymbol: { contains: term, mode: 'insensitive' } },
          { name: { contains: term, mode: 'insensitive' } },
        ],
      })),
    };
    if (terms.length === 1 && Number.isFinite(numericStrike)) {
      where.OR = [
        { symbol: { contains: terms[0], mode: 'insensitive' } },
        { tradingSymbol: { contains: terms[0], mode: 'insensitive' } },
        { name: { contains: terms[0], mode: 'insensitive' } },
        { strike: { equals: numericStrike } },
      ];
      delete where.AND;
    }
    const results = await this.prisma.instruments.findMany({
      where, take: 200,
      orderBy: [{ exchange: 'asc' }, { expiry: 'asc' }, { symbol: 'asc' }],
    });
    // Put exact strike matches and NFO option contracts ahead of broad text matches.
    if (terms.some((term) => /\d/.test(term))) {
      results.sort((a: any, b: any) => {
        const aExact = Number(a.strike) === numericStrike ? 0 : 1;
        const bExact = Number(b.strike) === numericStrike ? 0 : 1;
        if (aExact !== bExact) return aExact - bExact;
        if (a.exchange === 'NFO' && b.exchange !== 'NFO') return -1;
        if (b.exchange === 'NFO' && a.exchange !== 'NFO') return 1;
        return 0;
      });
    }
    return results;
  }
}
