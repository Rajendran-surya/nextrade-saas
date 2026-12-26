import { Injectable, BadRequestException, UnauthorizedException, ServiceUnavailableException, BadGatewayException, Logger } from '@nestjs/common';
import { isIP } from 'node:net';
import {
  BrokerAdapter, BrokerCredentials, BrokerSession, BrokerProfile, BrokerFunds,
  BrokerPosition, BrokerHolding, BrokerOrder, BrokerTrade, BrokerQuote,
  BrokerOrderAck, BrokerOrderStatus, BrokerCandle, NormalizedOrderRequest, OrderStatus,
  BrokerStaticIpRoute,
} from '../broker-adapter.interface';

const IPV4_BASE='https://apiconnect.angelone.in';
const IPV6_BASE='https://apiconnect-v2.angelone.in';

@Injectable()
export class AngelOneAdapter implements BrokerAdapter {
  readonly brokerCode = 'ANGELONE';
  private readonly logger = new Logger(AngelOneAdapter.name);

  // Angel One documents a maximum of 50 tokens per Market Data API request
  // and a rate limit of one request per second. Serialize batches per adapter.
  private marketDataQueue: Promise<void> = Promise.resolve();
  private lastMarketDataRequestAt = 0;

  private async getMarketDataBatch(
    session: BrokerSession,
    apiKey: string,
    exchangeTokens: Record<string, string[]>,
    mode = 'LTP',
  ) {
    let release!: () => void;
    const previous = this.marketDataQueue;
    this.marketDataQueue = new Promise<void>((resolve) => { release = resolve; });
    await previous;
    try {
      const waitMs = Math.max(0, 1000 - (Date.now() - this.lastMarketDataRequestAt));
      if (waitMs > 0) await new Promise((resolve) => setTimeout(resolve, waitMs));
      this.lastMarketDataRequestAt = Date.now();
      return await this.request(
        '/rest/secure/angelbroking/market/v1/quote/',
        session,
        apiKey,
        'POST',
        { mode, exchangeTokens },
      );
    } finally {
      release();
    }
  }

  private async getLegacyLtpData(session: BrokerSession, apiKey: string, instrument: { exchange: string; symbol: string; token: string }) {
    // Production SmartAPI compatibility fallback for tokens rejected by Market Data API.
    // This remains rate-limited and never manufactures a quote.
    let release!: () => void;
    const previous = this.marketDataQueue;
    this.marketDataQueue = new Promise<void>((resolve) => { release = resolve; });
    await previous;
    try {
      const waitMs = Math.max(0, 1000 - (Date.now() - this.lastMarketDataRequestAt));
      if (waitMs > 0) await new Promise((resolve) => setTimeout(resolve, waitMs));
      this.lastMarketDataRequestAt = Date.now();
      return await this.request(
        '/rest/secure/angelbroking/order/v1/getLtpData',
        session,
        apiKey,
        'POST',
        { exchange: instrument.exchange, tradingsymbol: instrument.symbol, symboltoken: instrument.token },
      );
    } finally {
      release();
    }
  }

  private async request(
    path: string,
    session: BrokerSession | null,
    apiKey: string,
    method = 'GET',
    body?: unknown,
    includeEnvelope = false,
    staticIpRoute?: BrokerStaticIpRoute,
  ) {
    const route = staticIpRoute ?? (session?.raw as any)?.staticIpRoute ?? null;
    const ipFamily=route?.ipFamily??'IPV4';
    const localIp = process.env.ANGELONE_CLIENT_LOCAL_IP ?? '';
    const publicIp=route?.publicIp??process.env.ANGELONE_CLIENT_PUBLIC_IP??'';
    const macAddress = (process.env.ANGELONE_MAC_ADDRESS ?? '').replace(/-/g, ':');
    if (isIP(localIp) === 0 || isIP(publicIp) === 0 || !/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(macAddress)) {
      throw new BadRequestException('Configure valid ANGELONE_CLIENT_LOCAL_IP, ANGELONE_CLIENT_PUBLIC_IP (registered static IP), and ANGELONE_MAC_ADDRESS in backend/.env');
    }
    const headers: Record<string, string> = {
      'Content-Type': 'application/json', Accept: 'application/json',
      'X-UserType': 'USER', 'X-SourceID': 'WEB',
      'X-ClientLocalIP': localIp,
      'X-ClientPublicIP': publicIp,
      'X-MACAddress': macAddress,
      'X-PrivateKey': apiKey,
    };
    if (session?.accessToken) headers.Authorization = `Bearer ${session.accessToken}`;
    const url=((ipFamily === 'IPV6' || ipFamily === 'BOTH') ? IPV6_BASE : IPV4_BASE)+path;
    const safeBody = body && typeof body === 'object'
      ? Object.fromEntries(Object.entries(body as Record<string, unknown>).map(([key, value]) =>
          /password|pin|totp|jwtToken|refreshToken|feedToken|accessToken|apiKey|secret|clientcode/i.test(key) ? [key, '[REDACTED]'] : [key, value]))
      : body;
    const redact = (value: any): any => {
      if (Array.isArray(value)) return value.map(redact);
      if (value && typeof value === 'object') {
        return Object.fromEntries(Object.entries(value).map(([key, item]) =>
          /authorization|jwtToken|refreshToken|feedToken|accessToken|apiKey|password|pin|totp|secret|clientcode/i.test(key)
            ? [key, '[REDACTED]'] : [key, redact(item)]));
      }
      return value;
    };
    const startedAt = Date.now();
    this.logger.log(`Angel One request ${JSON.stringify({
      method, url, headers: {
        'Content-Type': headers['Content-Type'], Accept: headers.Accept,
        'X-UserType': headers['X-UserType'], 'X-SourceID': headers['X-SourceID'],
        'X-ClientLocalIP': localIp, 'X-ClientPublicIP': publicIp,
        'X-MACAddress': macAddress, 'X-PrivateKey': '[REDACTED]',
        Authorization: session?.accessToken ? 'Bearer [REDACTED]' : undefined,
      }, route: { ipFamily, registeredPublicIp: route?.publicIp ?? null, trueIpProxyEnabled: Boolean(route?.proxyUrl) }, body: safeBody,
    })}`);
    let response: Response;
    let rawText = '';
    try {
      const proxyUrl=route?.proxyUrl as string|undefined;
      if((ipFamily === 'IPV6' || ipFamily === 'BOTH')&&!proxyUrl) throw new Error('Assigned Angel One IPv6 route has no configured TrueIP proxy.');
      if(proxyUrl) {
        const https=require('node:https'); const {HttpsProxyAgent}=require('https-proxy-agent');
        const agent=new HttpsProxyAgent(proxyUrl,{timeout:15000});
        try {
          const result=await new Promise<{status:number;headers:any;body:string}>((resolve,reject)=>{
            const request=https.request(url,{method,headers,agent,timeout:15000},(res:any)=>{
              let bodyText='';res.setEncoding('utf8');res.on('data',(chunk:string)=>bodyText+=chunk);
              res.on('end',()=>resolve({status:res.statusCode??502,headers:res.headers,body:bodyText}));
            });
            request.on('timeout',()=>request.destroy(new Error('Angel One request through TrueIP timed out.')));
            request.on('error',reject);if(body!==undefined)request.write(JSON.stringify(body));request.end();
          });
          response=new Response(result.body,{status:result.status,headers:result.headers});rawText=result.body;
        } finally {agent.destroy();}
      } else {
        response=await fetch(url,{method,headers,...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(15000)});
        rawText=await response.text();
      }
    } catch (error: any) {
      const transportError = route?.proxyUrl
        ? 'Configured TrueIP proxy transport failed.'
        : error?.message ?? 'Network error';
      this.logger.error(`Angel One transport failure ${JSON.stringify({
        method, url, durationMs: Date.now() - startedAt,
        message: transportError,
      })}`);
      throw new BadGatewayException({
        message: 'Unable to reach Angel One API',
        broker: 'ANGELONE', endpoint: url, method,
        transportError,
      });
    }
    let payload: any;
    try { payload = rawText ? JSON.parse(rawText) : {}; }
    catch { payload = { rawBody: rawText }; }
    this.logger.log(`Angel One response ${JSON.stringify({
      method, url, httpStatus: response.status, durationMs: Date.now() - startedAt,
      brokerStatus: payload?.status, errorCode: payload?.errorcode ?? null,
      message: payload?.message ?? null, body: redact(payload),
    })}`);
    const brokerErrorCode = payload?.errorcode ?? payload?.errorCode ?? null;
    if (!response.ok || payload.status === false || payload.success === false || Boolean(brokerErrorCode)) {
      let message = payload.message || brokerErrorCode || `Angel One API returned HTTP ${response.status}`;
      if (response.status === 403) {
        const errorCode = String(brokerErrorCode ?? '').toUpperCase();
        const diagnostic = errorCode === 'AG7002'
          ? 'Angel One rejected the request because the outgoing public IP does not match the registered static IP. Verify the actual egress IP used by this backend/account route and the IP registered in SmartAPI.'
          : 'Angel One denied access. Verify the SmartAPI API key and permissions, registered static IP versus the actual outgoing public IP, and that the broker session is valid.';
        message = `${message}. ${diagnostic}`;
      }
      if (response.status === 401 || response.status === 403) {
        // This is an upstream broker credential/IP/permission failure, not a
        // NexTrade user-session failure. Never expose it as HTTP 401 to Flutter:
        // the app's auth interceptor correctly refreshes/logs out on app 401s.
        throw new BadGatewayException({
          message, broker: 'ANGELONE', endpoint: url, method,
          httpStatus: response.status, errorCode: brokerErrorCode, brokerResponse: redact(payload),
        });
      }
      throw new BadGatewayException({
        message, broker: 'ANGELONE', endpoint: url, method,
        httpStatus: response.status, errorCode: brokerErrorCode, brokerResponse: redact(payload),
      });
    }
    if (!Object.prototype.hasOwnProperty.call(payload, 'data')) {
      throw new BadGatewayException({
        message: 'Angel One response did not contain a data field',
        broker: 'ANGELONE', endpoint: url, method,
        httpStatus: response.status, brokerResponse: redact(payload),
      });
    }
    return includeEnvelope
      ? { httpStatus: response.status, brokerPayload: redact(payload), data: payload.data }
      : payload.data;
  }

  async authenticate(credentials: BrokerCredentials): Promise<BrokerSession> {
    const clientId = credentials.clientId?.trim();
    const apiKey = credentials.apiKey?.trim();
    const pin = credentials.password;
    const totp = credentials.totp;
    if (!clientId || !apiKey || !pin || !totp) {
      throw new BadRequestException('Angel One requires client ID, API key, PIN and current authenticator TOTP');
    }
    const data: any = await this.request('/rest/auth/angelbroking/user/v1/loginByPassword', null, apiKey, 'POST', {
      clientcode: clientId, password: pin, totp,
    }, false, credentials.staticIpRoute);
    if (!data?.jwtToken || !data?.feedToken) throw new UnauthorizedException('Angel One login did not return a valid trading session');
    const now = new Date();
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit',
    }).formatToParts(now);
    const part = (type: string) => parts.find((item) => item.type === type)?.value ?? '';
    const sessionExpiresAt = new Date(
      Date.UTC(Number(part('year')), Number(part('month')) - 1, Number(part('day'))) -
      (5.5 * 60 * 60 * 1000) + 24 * 60 * 60 * 1000,
    );
    return {
      accessToken: data.jwtToken,
      refreshToken: data.refreshToken,
      clientId,
      expiresAt: sessionExpiresAt,
      raw: { feedToken: data.feedToken, apiKey, staticIpRoute: credentials.staticIpRoute },
    };
  }

  async refreshSession(session: BrokerSession): Promise<BrokerSession> {
    const apiKey = (session.raw as any)?.apiKey;
    if (!apiKey || !session.refreshToken) throw new UnauthorizedException('Angel One refresh credentials are unavailable; reconnect the account');
    const data: any = await this.request(
      '/rest/auth/angelbroking/jwt/v1/generateTokens',
      null,
      apiKey,
      'POST',
      { refreshToken: session.refreshToken },
      false,
      (session.raw as any)?.staticIpRoute,
    );
    return { ...session, accessToken: data.jwtToken, refreshToken: data.refreshToken, raw: { ...session.raw, feedToken: data.feedToken } };
  }

  async getProfile(session: BrokerSession): Promise<BrokerProfile> {
    const d: any = await this.request('/rest/secure/angelbroking/user/v1/getProfile', session, (session.raw as any).apiKey);
    return { clientId: d.clientcode, name: d.name, email: d.email, brokerCode: this.brokerCode, raw: d };
  }
  async getFunds(session: BrokerSession): Promise<BrokerFunds> {
    const d: any = await this.request('/rest/secure/angelbroking/user/v1/getRMS', session, (session.raw as any).apiKey);
    const availableCash = Number(d.availablecash ?? d.net ?? 0);
    return { availableCash, marginUsed: Number(d.utiliseddebits ?? 0), marginAvailable: availableCash, raw: d };
  }
  async getPositions(session: BrokerSession): Promise<BrokerPosition[]> {
    const d: any = await this.request('/rest/secure/angelbroking/order/v1/getPosition', session, (session.raw as any).apiKey);
    return (d ?? []).map((x: any) => ({ symbol: x.tradingsymbol, exchange: x.exchange, productType: x.producttype, quantity: Number(x.netqty ?? 0), averagePrice: Number(x.netprice ?? x.netavgprice ?? 0), ltp: Number(x.ltp ?? 0), unrealizedPnl: Number(x.pnl ?? 0), raw: x }));
  }
  async getHoldings(session: BrokerSession): Promise<BrokerHolding[]> {
    const d: any = await this.request('/rest/secure/angelbroking/portfolio/v1/getHolding', session, (session.raw as any).apiKey);
    return (d ?? []).map((x: any) => ({ symbol: x.tradingsymbol, exchange: x.exchange ?? 'NSE', quantity: Number(x.quantity ?? 0), averagePrice: Number(x.averageprice ?? 0), ltp: Number(x.ltp ?? 0), pnl: Number(x.pnl ?? 0), raw: x }));
  }
  async getOrders(session: BrokerSession): Promise<BrokerOrder[]> {
    const d: any = await this.request('/rest/secure/angelbroking/order/v1/getOrderBook', session, (session.raw as any).apiKey);
    return (d ?? []).map((x: any) => this.mapOrder(x));
  }
  async getTrades(session: BrokerSession): Promise<BrokerTrade[]> {
    const d: any = await this.request('/rest/secure/angelbroking/order/v1/getTradeBook', session, (session.raw as any).apiKey);
    return (d ?? []).map((x: any) => ({ brokerTradeId: String(x.tradeid), orderId: String(x.orderid), symbol: x.tradingsymbol, exchange: x.exchange, transactionType: x.transactiontype, quantity: Number(x.quantity), price: Number(x.price), tradedAt: new Date(x.filltime ?? Date.now()), raw: x }));
  }
  async getQuotes(session: BrokerSession, symbols: string[]): Promise<BrokerQuote[]> {
    const tokens = symbols
      .map((value) => value.split('|'))
      .filter((value) => value.length >= 3 && value[0] && value[1] && value[2])
      .map(([exchange, symbol, token]) => ({
        exchange: exchange.toUpperCase(),
        symbol,
        token: String(token),
      }));
    if (!tokens.length) return [];

    const output: BrokerQuote[] = [];
    // Official Angel One Market Data API: up to 50 tokens per request.
    // Keep exchange buckets separate and never substitute simulated/stale prices.
    for (let offset = 0; offset < tokens.length; offset += 50) {
      const batch = tokens.slice(offset, offset + 50);
      const exchangeTokens: Record<string, string[]> = {};
      for (const item of batch) {
        (exchangeTokens[item.exchange] ??= []).push(item.token);
      }

      let response: any = null;
      let marketDataErrorCode: string | null = null;
      try {
        response = await this.getMarketDataBatch(
          session,
          (session.raw as any).apiKey,
          exchangeTokens,
        );
      } catch (error: any) {
        const errorResponse = typeof error?.getResponse === 'function' ? error.getResponse() : error?.response;
        marketDataErrorCode = String(errorResponse?.errorCode ?? errorResponse?.errorcode ?? '');
        if (marketDataErrorCode !== 'AB4030') throw error;
        this.logger.warn(`Angel One Market Data API rejected token batch; trying official LTP endpoint per instrument ${JSON.stringify({
          exchangeTokens, errorCode: marketDataErrorCode,
        })}`);
      }

      const fetched = Array.isArray(response?.fetched)
        ? response.fetched
        : Array.isArray(response)
          ? response
          : [];
      const byToken = new Map<string, any>();
      for (const item of fetched) {
        const token = String(item?.symbolToken ?? item?.symboltoken ?? item?.token ?? '');
        if (token) byToken.set(token, item);
      }

      for (const requested of batch) {
        let data = byToken.get(requested.token);
        if (!data && marketDataErrorCode === 'AB4030') {
          try {
            const legacy = await this.getLegacyLtpData(
              session,
              (session.raw as any).apiKey,
              requested,
            );
            if (Number(legacy?.ltp) > 0) {
              data = { ...legacy, ltp: legacy.ltp, source: 'GET_LTP_DATA' };
            }
          } catch (fallbackError: any) {
            this.logger.warn(`Angel One production LTP fallback failed ${JSON.stringify({
              exchange: requested.exchange,
              tradingSymbol: requested.symbol,
              instrumentToken: requested.token,
              message: fallbackError?.message ?? 'Broker request failed',
            })}`);
          }
        }
        const ltp = Number(data?.ltp);
        if (!Number.isFinite(ltp) || ltp <= 0) {
          this.logger.warn(`Angel One did not return a valid LTP ${JSON.stringify({
            exchange: requested.exchange,
            tradingSymbol: requested.symbol,
            instrumentToken: requested.token,
            marketDataErrorCode,
            unfetched: response?.unfetched ?? null,
          })}`);
          continue;
        }
        output.push({
          symbol: requested.symbol,
          exchange: requested.exchange,
          ltp,
          bid: 0,
          ask: 0,
          change: Number(data?.netChange ?? 0),
          changePercent: Number(data?.percentChange ?? 0),
          timestamp: data?.exchFeedTime ? new Date(data.exchFeedTime) : new Date(),
          raw: data,
        });
      }
    }
    return output;
  }
  async getMarketDepth(session: BrokerSession, symbol: string, exchange: string, token: string): Promise<any> {
    const response: any = await this.getMarketDataBatch(
      session, (session.raw as any).apiKey, { [exchange.toUpperCase()]: [String(token)] }, 'FULL',
    );
    const fetched = Array.isArray(response?.fetched) ? response.fetched : [];
    const row = fetched.find((item: any) => String(item?.symbolToken ?? item?.symboltoken ?? item?.token ?? '') === String(token));
    if (!row) return { symbol, exchange, marketDataStatus: 'UNAVAILABLE', bids: [], asks: [] };
    const depth = row.depth ?? {};
    const normalize = (levels: any[]) => (Array.isArray(levels) ? levels : []).slice(0, 5).map((level: any) => ({
      price: Number(level.price ?? 0), quantity: Number(level.quantity ?? 0), orders: Number(level.orders ?? 0),
    })).filter((level: any) => Number.isFinite(level.price) && level.price > 0 && Number.isFinite(level.quantity));
    return {
      symbol, exchange, ltp: Number(row.ltp ?? 0),
      bids: normalize(depth.buy), asks: normalize(depth.sell),
      timestamp: row.exchFeedTime ? new Date(row.exchFeedTime).toISOString() : new Date().toISOString(),
      marketDataStatus: 'LIVE', source: 'ANGELONE_MARKET_DATA_FULL',
    };
  }

  async getCandles(session: BrokerSession, symbolToken: string, exchange: string, interval: string, fromDate: string, toDate: string): Promise<BrokerCandle[]> {
    const data: any = await this.request('/rest/secure/angelbroking/historical/v1/getCandleData', session, (session.raw as any).apiKey, 'POST', {
      exchange, symboltoken: symbolToken, interval, fromdate: fromDate, todate: toDate,
    });
    return (data ?? []).map((row: any[]) => ({
      timestamp: String(row[0]), open: Number(row[1]), high: Number(row[2]),
      low: Number(row[3]), close: Number(row[4]), volume: Number(row[5] ?? 0),
    }));
  }

  async subscribeMarketData(_session: BrokerSession, _symbols: string[], _onTick: (quote: BrokerQuote) => void): Promise<void> {
    throw new ServiceUnavailableException('Use the Angel One SmartAPI WebSocket stream service; REST quote polling is available until stream is established.');
  }
  async placeOrder(session: BrokerSession, order: NormalizedOrderRequest): Promise<BrokerOrderAck> {
    const symbolToken = String((order as any).symbolToken ?? '').trim();
    const quantity = Number(order.quantity);
    const transactionType = String(order.transactionType).toUpperCase();
    const orderType = String(order.orderType).toUpperCase();
    const exchange = String(order.exchange).toUpperCase();
    const productType = String(order.productType).toUpperCase();
    if (!symbolToken) throw new BadRequestException('A valid instrument token from the daily scrip master is required');
    if (!session?.accessToken || !session.clientId || !(session.raw as any)?.apiKey) {
      throw new UnauthorizedException('Angel One account session is incomplete. Reconnect the broker account.');
    }
    if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Angel One order quantity must be a positive whole number');
    if (!['BUY', 'SELL'].includes(transactionType)) throw new BadRequestException('Invalid Angel One transaction type');
    if (!['MARKET', 'LIMIT', 'STOPLOSS_LIMIT', 'STOPLOSS_MARKET'].includes(orderType)) throw new BadRequestException('Invalid Angel One order type');
    if (!['NSE', 'BSE', 'NFO', 'MCX', 'BFO'].includes(exchange)) throw new BadRequestException('Unsupported Angel One exchange');
    if (!['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].includes(productType)) throw new BadRequestException('Unsupported Angel One product type');

    // Send the order once and immediately return Angel One's actual response.
    // Order-book verification is a separate read and must not hide the placement response.
    const body = {
      variety: 'NORMAL',
      tradingsymbol: order.symbol,
      symboltoken: symbolToken,
      transactiontype: transactionType,
      exchange,
      ordertype: orderType,
      producttype: productType,
      duration: order.validity ?? 'DAY',
      price: String(orderType === 'MARKET' ? 0 : order.price ?? 0),
      triggerprice: String(order.triggerPrice ?? 0),
      quantity: String(quantity),
      disclosedquantity: String(order.disclosedQuantity ?? 0),
      squareoff: '0',
      stoploss: '0',
      ...(order.clientOrderId ? { ordertag: order.clientOrderId.slice(0, 20) } : {}),
    };
    const response: any = await this.request(
      '/rest/secure/angelbroking/order/v1/placeOrder',
      session, (session.raw as any).apiKey, 'POST', body, true,
    );
    const data = response?.data;
    const brokerOrderIdValue = data?.orderid ?? data?.orderId ?? null;
    const brokerOrderId = brokerOrderIdValue == null ? undefined : String(brokerOrderIdValue);
    return {
      brokerOrderId,
      clientOrderId: order.clientOrderId,
      status: 'BROKER_ACKNOWLEDGED',
      message: response?.brokerPayload?.message ?? 'Angel One returned an HTTP success response. Check the broker Order Book for final order status.',
      raw: {
        httpStatus: response?.httpStatus ?? null,
        brokerResponse: response?.brokerPayload ?? null,
        brokerData: data ?? null,
        orderBookVerified: false,
      },
    };
  }
  async modifyOrder(session: BrokerSession, orderId: string, changes: any): Promise<BrokerOrderAck> {
    // The executions service has already fetched and validated this exact live order
    // from the selected account's Angel One Order Book. Reuse its raw broker fields;
    // do not make a second Order Book request immediately before modifyOrder.
    const raw = changes.currentBrokerOrder ?? {};
    const orderType = String(changes.orderType ?? raw.ordertype ?? '').toUpperCase();
    const body = {
      variety: raw.variety ?? 'NORMAL',
      orderid: orderId,
      ordertype: orderType,
      producttype: changes.productType ?? raw.producttype,
      duration: changes.validity ?? raw.duration ?? 'DAY',
      price: String(orderType === 'MARKET' || orderType === 'STOPLOSS_MARKET' ? 0 : changes.price ?? raw.price ?? 0),
      triggerprice: String(changes.triggerPrice ?? raw.triggerprice ?? 0),
      quantity: String(changes.quantity ?? raw.quantity ?? 0),
      tradingsymbol: raw.tradingsymbol,
      symboltoken: raw.symboltoken,
      exchange: raw.exchange,
    };
    // Preserve the exact variety and instrument identity from this account's
    // broker Order Book; do not send a guessed or incomplete modify request.
    const missing = ['variety', 'ordertype', 'producttype', 'duration', 'tradingsymbol', 'symboltoken', 'exchange']
      .filter((key) => body[key] === undefined || body[key] === null || String(body[key]).length === 0);
    if (missing.length) throw new BadRequestException(`The live broker order is missing required modify fields: ${missing.join(', ')}`);
    if (!body.symboltoken) throw new BadRequestException('The broker order does not contain an instrument token and cannot be modified safely');
    const response: any = await this.request('/rest/secure/angelbroking/order/v1/modifyOrder', session, (session.raw as any).apiKey, 'POST', body, true);
    return {
      brokerOrderId: orderId, status: 'MODIFY_REQUESTED',
      message: response?.brokerPayload?.message ?? 'Angel One returned a successful modify response. Verify the updated order in the broker Order Book.',
      raw: { httpStatus: response?.httpStatus ?? null, brokerResponse: response?.brokerPayload ?? null, brokerData: response?.data ?? null, orderBookVerified: false },
    };
  }
  async cancelOrder(session: BrokerSession, orderId: string): Promise<BrokerOrderAck> {
    const response: any = await this.request('/rest/secure/angelbroking/order/v1/cancelOrder', session, (session.raw as any).apiKey, 'POST', { variety: 'NORMAL', orderid: orderId }, true);
    return {
      brokerOrderId: orderId, status: 'CANCEL_REQUESTED',
      message: response?.brokerPayload?.message ?? 'Angel One returned a successful cancel response. Verify the final order status in the broker Order Book.',
      raw: { httpStatus: response?.httpStatus ?? null, brokerResponse: response?.brokerPayload ?? null, brokerData: response?.data ?? null, orderBookVerified: false },
    };
  }
  async getOrderStatus(session: BrokerSession, orderId: string): Promise<BrokerOrderStatus> {
    const orders = await this.getOrders(session);
    const order = orders.find((x) => x.brokerOrderId === orderId);
    if (!order) throw new BadRequestException('Order not found in Angel One order book');
    return { brokerOrderId: orderId, status: order.status, brokerStatus: order.brokerStatus, filledQuantity: order.filledQuantity, averagePrice: order.averagePrice, raw: order.raw };
  }
  async disconnect(session: BrokerSession): Promise<void> {
    const clientId = session.clientId;
    if (clientId) await this.request('/rest/secure/angelbroking/user/v1/logout', session, (session.raw as any).apiKey, 'POST', { clientcode: clientId });
  }
  normalizeOrderStatus(status: string): OrderStatus {
    const value = status.toUpperCase();
    if (['COMPLETE', 'COMPLETED'].includes(value)) return OrderStatus.COMPLETED;
    if (['OPEN', 'TRIGGER PENDING'].includes(value)) return OrderStatus.OPEN;
    if (['PARTIALLY EXECUTED', 'PARTIAL'].includes(value)) return OrderStatus.PARTIAL;
    if (value === 'CANCELLED') return OrderStatus.CANCELLED;
    if (value === 'REJECTED') return OrderStatus.REJECTED;
    if (['PENDING', 'AMO REQ RECEIVED'].includes(value)) return OrderStatus.PENDING;
    return OrderStatus.ERROR;
  }
  getWebsocketUrl(): string { return 'wss://smartapisocket.angelone.in/smart-stream'; }

  private mapOrder(x: any): BrokerOrder {
    return { brokerOrderId: String(x.orderid), clientOrderId: x.ordertag, symbol: x.tradingsymbol, exchange: x.exchange, transactionType: x.transactiontype, orderType: x.ordertype, productType: x.producttype, quantity: Number(x.quantity ?? 0), price: Number(x.price ?? 0), triggerPrice: Number(x.triggerprice ?? 0), filledQuantity: Number(x.filledshares ?? 0), averagePrice: Number(x.averageprice ?? 0), status: this.normalizeOrderStatus(x.orderstatus).toString(), brokerStatus: x.orderstatus, placedAt: x.updatetime ? new Date(x.updatetime) : undefined, raw: x };
  }
}
