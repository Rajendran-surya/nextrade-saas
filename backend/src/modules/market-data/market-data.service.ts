import { Injectable, Logger, OnModuleInit, OnModuleDestroy, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { randomUUID } from 'node:crypto';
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
  private readonly indexStreams = new Map<string, {
    tenantId: string;
    tokens: Map<string, string>;
    subscribers: Set<(tick: Record<string, unknown>) => void>;
    statusSubscribers: Set<(status: Record<string, unknown>) => void>;
    socket?: WebSocket;
    heartbeat?: NodeJS.Timeout;
    reconnect?: NodeJS.Timeout;
    connecting: boolean;
    stopped: boolean;
  }>();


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

  onModuleDestroy() {
    if (this.dailyImport) clearInterval(this.dailyImport);
    for (const state of this.indexStreams.values()) {
      state.stopped = true;
      if (state.heartbeat) clearInterval(state.heartbeat);
      if (state.reconnect) clearTimeout(state.reconnect);
      state.socket?.close(1000, 'Market data service shutting down');
    }
    this.indexStreams.clear();
  }

  async importScripMaster() {
    if (this.importing) throw new Error('Scrip master import is already running');
    this.importing = true;
    try {
      const response = await fetch(SCRIP_MASTER_URL, { headers: { Accept: 'application/json' } });
      if (!response.ok) throw new Error(`Angel One scrip master download failed: HTTP ${response.status}`);
      const rows: any = await response.json();
      if (!Array.isArray(rows) || rows.length < 1000) throw new Error(`Angel One returned an invalid/incomplete scrip master (${Array.isArray(rows) ? rows.length : 0} rows)`);

      const columns = ['id', 'symbol', 'exchange', 'name', 'instrumentToken', 'expiry', 'strike', 'lotSize', 'instrumentType', 'tickSize', 'tradingSymbol', 'source', 'updatedAt', 'isActive'];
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
            id: randomUUID(),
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
          const placeholders = rowValues.map((value, index) => {
            values.push(value);
            const placeholder = `$${values.length}`;
            return ['strike', 'tickSize'].includes(columns[index]) ? `${placeholder}::numeric` : placeholder;
          });
          return `(${placeholders.join(', ')})`;
        }).join(', ');
        const updates = columns.filter((column) => !['id', 'exchange', 'instrumentToken'].includes(column))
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

  async getMarketDepth(symbol: string, exchange: string, tenantId: string) {
    const instrument = await this.prisma.instruments.findFirst({
      where: { exchange: exchange.toUpperCase(), isActive: true, OR: [
        { symbol: { equals: symbol, mode: 'insensitive' } },
        { tradingSymbol: { equals: symbol, mode: 'insensitive' } },
      ] },
    });
    if (!instrument?.instrumentToken) throw new NotFoundException('Instrument/token not found in imported scrip master');
    const account = await this.prisma.brokerAccounts.findFirst({
      where: { tenantId, deletedAt: null, accountStatus: 'ACTIVE', authStatus: 'AUTHENTICATED',
        connectionStatus: 'CONNECTED', broker: { code: 'ANGELONE' } },
      orderBy: { lastLoginAt: 'desc' },
    });
    if (!account) return { symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, bids: [], asks: [], marketDataStatus: 'BROKER_NOT_CONNECTED' };
    const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
    if (typeof live.adapter.getMarketDepth !== 'function') {
      return { symbol: instrument.tradingSymbol ?? instrument.symbol, exchange, bids: [], asks: [], marketDataStatus: 'BROKER_NOT_SUPPORTED' };
    }
    return live.adapter.getMarketDepth(live.session, instrument.tradingSymbol ?? instrument.symbol, exchange.toUpperCase(), instrument.instrumentToken);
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
    const requested = Array.from(new Set(symbols.map((value) => value.trim()).filter(Boolean)));
    if (!requested.length) return [];
    const instruments = await this.prisma.instruments.findMany({
      where: {
        exchange: exchange.toUpperCase(),
        isActive: true,
        OR: requested.flatMap((symbol) => [
          { symbol: { equals: symbol, mode: 'insensitive' } },
          { tradingSymbol: { equals: symbol, mode: 'insensitive' } },
        ]),
      },
    });
    const instrumentByName = new Map<string, any>();
    for (const instrument of instruments) {
      instrumentByName.set(String(instrument.symbol).toUpperCase(), instrument);
      if (instrument.tradingSymbol) instrumentByName.set(String(instrument.tradingSymbol).toUpperCase(), instrument);
    }
    const found = Array.from(new Set(instruments.map((instrument: any) => instrument.id)))
      .map((id) => instruments.find((instrument: any) => instrument.id === id));
    if (!found.length) return requested.map((symbol) => ({
      symbol, exchange, ltp: null, marketDataStatus: 'INSTRUMENT_NOT_FOUND',
    }));

    const account = await this.prisma.brokerAccounts.findFirst({
      where: {
        tenantId, deletedAt: null, accountStatus: 'ACTIVE',
        authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED',
        broker: { code: 'ANGELONE' },
      },
      orderBy: { lastLoginAt: 'desc' },
    });
    if (!account) return requested.map((symbol) => ({
      symbol, exchange, ltp: null, instrument: instrumentByName.get(symbol.toUpperCase()) ?? null,
      marketDataStatus: 'BROKER_NOT_CONNECTED',
    }));

    const live = await this.brokerAccounts.getLiveSession(account.id, tenantId);
    const quotes = await live.adapter.getQuotes(live.session, found.map((instrument: any) =>
      `${exchange.toUpperCase()}|${instrument.tradingSymbol ?? instrument.symbol}|${instrument.instrumentToken}`,
    ));
    const quoteBySymbol = new Map<string, any>(quotes.map((quote: any) => [String(quote.symbol).toUpperCase(), quote] as [string, any]));
    return requested.map((symbol) => {
      const instrument = instrumentByName.get(symbol.toUpperCase());
      if (!instrument) return { symbol, exchange, ltp: null, marketDataStatus: 'INSTRUMENT_NOT_FOUND' };
      const quote = quoteBySymbol.get(String(instrument.tradingSymbol ?? instrument.symbol).toUpperCase());
      return quote
        ? { ...quote, instrument, marketDataStatus: 'LIVE' }
        : { symbol: instrument.symbol, exchange, instrument, ltp: null, marketDataStatus: 'UNAVAILABLE' };
    });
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

  /**
   * Fan out a single authenticated Angel One SmartAPI stream to all terminal
   * sessions for the same broker account. No REST polling is used for ticks.
   */
  async subscribeIndexTicks(tenantId: string, onTick: (tick: Record<string, unknown>) => void, onStatus?: (status: Record<string, unknown>) => void): Promise<() => void> {
    const account = await this.prisma.brokerAccounts.findFirst({
      where: {
        tenantId, deletedAt: null, accountStatus: 'ACTIVE', authStatus: 'AUTHENTICATED',
        connectionStatus: 'CONNECTED', broker: { code: 'ANGELONE' },
      },
      orderBy: { lastLoginAt: 'desc' },
      select: { id: true, clientId: true },
    });
    if (!account) throw new ServiceUnavailableException('Connect an authenticated Angel One account to receive live index prices.');

    const [nifty, bankNifty] = await Promise.all([
      this.prisma.instruments.findFirst({
        where: { exchange: 'NSE', isActive: true, instrumentToken: '99926000' },
        select: { instrumentToken: true },
      }),
      this.prisma.instruments.findFirst({
        where: { exchange: 'NSE', isActive: true, instrumentToken: '99926009' },
        select: { instrumentToken: true },
      }),
    ]);
    if (!nifty || !bankNifty) {
      throw new ServiceUnavailableException('NIFTY 50 and BANKNIFTY index tokens are missing. Refresh the Angel One scrip master first.');
    }

    let state = this.indexStreams.get(account.id);
    if (!state) {
      state = {
        tenantId,
        tokens: new Map([[nifty.instrumentToken, 'NIFTY'], [bankNifty.instrumentToken, 'BANKNIFTY']]),
        subscribers: new Set(),
        statusSubscribers: new Set(),
        connecting: false,
        stopped: false,
      };
      this.indexStreams.set(account.id, state);
    }
    state.subscribers.add(onTick);
    if (onStatus) state.statusSubscribers.add(onStatus);
    if (!state.socket && !state.connecting && !state.reconnect) void this.connectIndexStream(account.id, state);

    return () => {
      const current = this.indexStreams.get(account.id);
      if (!current) return;
      current.subscribers.delete(onTick);
      if (onStatus) current.statusSubscribers.delete(onStatus);
      if (current.subscribers.size === 0) {
        current.stopped = true;
        if (current.heartbeat) clearInterval(current.heartbeat);
        if (current.reconnect) clearTimeout(current.reconnect);
        current.socket?.close(1000, 'No active terminal subscribers');
        this.indexStreams.delete(account.id);
      }
    };
  }


  private notifyIndexStreamStatus(
    state: { statusSubscribers: Set<(status: Record<string, unknown>) => void> },
    status: Record<string, unknown>,
  ) {
    for (const subscriber of state.statusSubscribers) {
      try { subscriber(status); } catch { /* A disconnected UI must not interrupt the broker feed. */ }
    }
  }

  private async connectIndexStream(accountId: string, state: {
    tenantId: string;
    tokens: Map<string, string>;
    subscribers: Set<(tick: Record<string, unknown>) => void>;
    statusSubscribers: Set<(status: Record<string, unknown>) => void>;
    socket?: WebSocket;
    heartbeat?: NodeJS.Timeout;
    reconnect?: NodeJS.Timeout;
    connecting: boolean;
    stopped: boolean;
  }) {
    if (state.stopped || state.connecting || state.subscribers.size === 0) return;
    state.connecting = true;
    this.notifyIndexStreamStatus(state, { status: 'CONNECTING', message: 'Connecting to Angel One market feed' });
    try {
      const live = await this.brokerAccounts.getLiveSession(accountId, state.tenantId);
      const apiKey = String(live.session.raw?.apiKey ?? '');
      const feedToken = String(live.session.raw?.feedToken ?? '');
      if (!apiKey || !feedToken || !live.session.accessToken || !live.session.clientId) {
        throw new ServiceUnavailableException('Angel One session is missing its feed token. Log in to the broker again.');
      }
      const url = new URL(live.adapter.getWebsocketUrl());
      // Angel One documents query-string authentication for browser WebSocket clients.
      url.searchParams.set('clientCode', live.session.clientId);
      url.searchParams.set('feedToken', feedToken);
      url.searchParams.set('apiKey', apiKey);
      const socket = new WebSocket(url.toString());
      state.socket = socket;
      socket.binaryType = 'arraybuffer';

      socket.addEventListener('open', () => {
        state.connecting = false;
        socket.send(JSON.stringify({
          correlationID: 'NEXTRADE01',
          action: 1,
          params: {
            mode: 1,
            tokenList: [{ exchangeType: 1, tokens: Array.from(state.tokens.keys()) }],
          },
        }));
        state.heartbeat = setInterval(() => {
          if (socket.readyState === WebSocket.OPEN) socket.send('ping');
        }, 25000);
        this.notifyIndexStreamStatus(state, { status: 'LIVE', message: 'Angel One live index feed connected' });
        this.logger.log(`Angel One index stream connected for account ${accountId}`);
      });

      socket.addEventListener('message', (event: MessageEvent) => {
        const data = event.data;
        if (typeof data === 'string') return; // heartbeat pong / text control response
        let bytes: Uint8Array;
        if (data instanceof ArrayBuffer) bytes = new Uint8Array(data);
        else if (ArrayBuffer.isView(data)) bytes = new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
        else return;
        // SmartAPI LTP packet: 51 bytes, little-endian; LTP is int32 at byte offset 43, paise.
        if (bytes.byteLength < 51) return;
        const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        const mode = view.getUint8(0);
        if (mode !== 1) return;
        const tokenBytes = bytes.slice(2, 27);
        const token = new TextDecoder().decode(tokenBytes).replace(/\0/g, '').trim();
        const symbol = state.tokens.get(token);
        if (!symbol) return;
        const ltp = view.getInt32(43, true) / 100;
        const exchangeTimestamp = Number(view.getBigInt64(35, true));
        if (!Number.isFinite(ltp) || ltp <= 0) return;
        const tick = {
          symbol, exchange: 'NSE', instrumentToken: token, ltp,
          timestamp: Number.isFinite(exchangeTimestamp) && exchangeTimestamp > 0
            ? new Date(exchangeTimestamp).toISOString() : new Date().toISOString(),
          receivedAt: new Date().toISOString(),
          source: 'ANGELONE_WEBSOCKET',
        };
        for (const subscriber of state.subscribers) {
          try { subscriber(tick); } catch (error) { this.logger.warn('Index tick subscriber failed'); }
        }
      });

      socket.addEventListener('error', () => {
        this.notifyIndexStreamStatus(state, { status: 'RECONNECTING', message: 'Angel One feed interrupted; reconnecting' });
        this.logger.warn(`Angel One index stream transport error for account ${accountId}`);
      });
      socket.addEventListener('close', () => {
        this.notifyIndexStreamStatus(state, { status: 'RECONNECTING', message: 'Angel One feed disconnected; reconnecting' });
        if (state.heartbeat) clearInterval(state.heartbeat);
        state.heartbeat = undefined;
        state.socket = undefined;
        state.connecting = false;
        if (!state.stopped && state.subscribers.size > 0) {
          state.reconnect = setTimeout(() => {
            state.reconnect = undefined;
            void this.connectIndexStream(accountId, state);
          }, 5000);
        }
      });
    } catch (error: any) {
      state.connecting = false;
      this.notifyIndexStreamStatus(state, { status: 'RECONNECTING', message: 'Unable to establish live feed; retrying connection' });
      this.logger.error(`Unable to establish Angel One index stream: ${error?.message ?? error}`);
      if (!state.stopped && state.subscribers.size > 0) {
        state.reconnect = setTimeout(() => {
          state.reconnect = undefined;
          void this.connectIndexStream(accountId, state);
        }, 10000);
      }
    }
  }


}
