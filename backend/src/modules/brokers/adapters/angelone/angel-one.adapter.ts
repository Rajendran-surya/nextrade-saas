import { Injectable, BadRequestException, UnauthorizedException, ServiceUnavailableException, BadGatewayException, Logger } from '@nestjs/common';
import { isIP } from 'node:net';
import {
  BrokerAdapter, BrokerCredentials, BrokerSession, BrokerProfile, BrokerFunds,
  BrokerPosition, BrokerHolding, BrokerOrder, BrokerTrade, BrokerQuote,
  BrokerOrderAck, BrokerOrderStatus, BrokerCandle, NormalizedOrderRequest, OrderStatus,
} from '../broker-adapter.interface';

const BASE = 'https://apiconnect.angelone.in';

@Injectable()
export class AngelOneAdapter implements BrokerAdapter {
  readonly brokerCode = 'ANGELONE';
  private readonly logger = new Logger(AngelOneAdapter.name);

  private async request(path: string, session: BrokerSession | null, apiKey: string, method = 'GET', body?: unknown) {
    const localIp = process.env.ANGELONE_CLIENT_LOCAL_IP ?? '';
    const publicIp = process.env.ANGELONE_CLIENT_PUBLIC_IP ?? '';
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
    const url = BASE + path;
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
      }, body: safeBody,
    })}`);
    let response: Response;
    let rawText = '';
    try {
      response = await fetch(url, {
        method, headers, ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        signal: AbortSignal.timeout(15000),
      });
      rawText = await response.text();
    } catch (error: any) {
      this.logger.error(`Angel One transport failure ${JSON.stringify({
        method, url, durationMs: Date.now() - startedAt,
        message: error?.message ?? 'Network error',
      })}`);
      throw new BadGatewayException({
        message: 'Unable to reach Angel One API',
        broker: 'ANGELONE', endpoint: url, method,
        transportError: error?.message ?? 'Network error',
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
    if (!response.ok || payload.status === false || payload.errorcode) {
      const message = payload.message || payload.errorcode || `Angel One API returned HTTP ${response.status}`;
      if (response.status === 401 || response.status === 403) {
        throw new UnauthorizedException({
          message, broker: 'ANGELONE', endpoint: url, method,
          httpStatus: response.status, errorCode: payload.errorcode ?? null, brokerResponse: payload,
        });
      }
      throw new BadGatewayException({
        message, broker: 'ANGELONE', endpoint: url, method,
        httpStatus: response.status, errorCode: payload.errorcode ?? null, brokerResponse: payload,
      });
    }
    if (!Object.prototype.hasOwnProperty.call(payload, 'data')) {
      throw new BadGatewayException({
        message: 'Angel One response did not contain a data field',
        broker: 'ANGELONE', endpoint: url, method,
        httpStatus: response.status, brokerResponse: payload,
      });
    }
    return payload.data;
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
    });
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
      raw: { feedToken: data.feedToken, apiKey },
    };
  }

  async refreshSession(session: BrokerSession): Promise<BrokerSession> {
    const apiKey = (session.raw as any)?.apiKey;
    if (!apiKey || !session.refreshToken) throw new UnauthorizedException('Angel One refresh credentials are unavailable; reconnect the account');
    const data: any = await this.request('/rest/auth/angelbroking/jwt/v1/generateTokens', null, apiKey, 'POST', { refreshToken: session.refreshToken });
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
    const tokens = symbols.map((v) => v.split('|')).filter((v) => v.length >= 3);
    const output: BrokerQuote[] = [];
    for (const [exchange, symbol, token] of tokens) {
      const response: any = await this.request('/rest/secure/angelbroking/order/v1/getLtpData', session, (session.raw as any).apiKey, 'POST', { exchange, tradingsymbol: symbol, symboltoken: token });
      const d = Array.isArray(response) ? response[0] : response;
      if (d && Number.isFinite(Number(d.ltp))) output.push({ symbol, exchange, ltp: Number(d.ltp), bid: 0, ask: 0, change: 0, changePercent: 0, timestamp: new Date(), raw: d });
    }
    return output;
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
    const profile = await this.getProfile(session);
    if (String(profile.clientId).trim().toUpperCase() !== String(session.clientId).trim().toUpperCase()) {
      throw new UnauthorizedException({
        message: 'The authenticated Angel One client code does not match the configured broker account.',
        expectedClientCode: '[REDACTED]', actualClientCode: '[REDACTED]',
      });
    }
    if (!Number.isInteger(quantity) || quantity <= 0) throw new BadRequestException('Angel One order quantity must be a positive whole number');
    if (!['BUY', 'SELL'].includes(transactionType)) throw new BadRequestException('Invalid Angel One transaction type');
    if (!['MARKET', 'LIMIT', 'STOPLOSS_LIMIT', 'STOPLOSS_MARKET'].includes(orderType)) throw new BadRequestException('Invalid Angel One order type');
    if (!['NSE', 'BSE', 'NFO', 'MCX', 'BFO'].includes(exchange)) throw new BadRequestException('Unsupported Angel One exchange');
    if (!['INTRADAY', 'DELIVERY', 'CARRYFORWARD'].includes(productType)) throw new BadRequestException('Unsupported Angel One product type');

    // SmartAPI expects DELIVERY (not CNC) for cash-and-carry equity orders.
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
    const d: any = await this.request(
      '/rest/secure/angelbroking/order/v1/placeOrder',
      session, (session.raw as any).apiKey, 'POST', body,
    );
    const brokerOrderId = String(d?.orderid ?? d?.orderId ?? '');
    if (!/^\d{10,}$/.test(brokerOrderId)) {
      throw new BadGatewayException({
        message: 'Angel One did not return a valid broker order ID. Do not retry until the broker order book is checked.',
        broker: 'ANGELONE', endpoint: BASE + '/rest/secure/angelbroking/order/v1/placeOrder',
        brokerResponse: d ?? null,
      });
    }

    // The API response is only an acknowledgement. Confirm the exact broker order
    // against Angel One's own order book before reporting it as broker-confirmed.
    let brokerOrder: BrokerOrder | undefined;
    let lastOrderBookError: string | undefined;
    for (const delay of [0, 500, 1200, 2200]) {
      if (delay) await new Promise((resolve) => setTimeout(resolve, delay));
      try {
        const rows = await this.getOrders(session);
        brokerOrder = rows.find((row) => row.brokerOrderId === brokerOrderId);
        if (brokerOrder) break;
      } catch (error: any) {
        lastOrderBookError = error?.message ?? 'Order book query failed';
      }
    }
    if (!brokerOrder) {
      this.logger.warn(`Angel One order acknowledgement not yet visible in order book ${JSON.stringify({
        brokerOrderId, clientId: session.clientId, symbol: order.symbol, exchange,
        orderBookError: lastOrderBookError ?? null,
      })}`);
      return {
        brokerOrderId, clientOrderId: order.clientOrderId, status: 'BROKER_ACK_UNVERIFIED',
        message: 'Angel One returned an order ID, but the order was not found in its Order Book during verification. Do not submit it again until you check the broker Order Book.',
        raw: { placeOrderResponse: d, orderBookVerified: false, orderBookError: lastOrderBookError ?? null },
      };
    }
    return {
      brokerOrderId, clientOrderId: order.clientOrderId, status: 'BROKER_CONFIRMED',
      message: `Order verified in Angel One Order Book with broker status: ${brokerOrder.brokerStatus}`,
      raw: { placeOrderResponse: d, orderBookVerified: true, orderBookEntry: brokerOrder.raw },
    };
  }
  async modifyOrder(session: BrokerSession, orderId: string, changes: any): Promise<BrokerOrderAck> {
    const current = (await this.getOrders(session)).find((order) => order.brokerOrderId === orderId);
    if (!current) throw new BadRequestException('Order was not found in the Angel One order book');
    const raw = current.raw ?? {};
    const body = {
      variety: raw.variety ?? 'NORMAL',
      orderid: orderId,
      ordertype: changes.orderType ?? raw.ordertype ?? current.orderType,
      producttype: changes.productType ?? raw.producttype ?? current.productType,
      duration: changes.validity ?? raw.duration ?? 'DAY',
      price: String(changes.price ?? raw.price ?? current.price ?? 0),
      triggerprice: String(changes.triggerPrice ?? raw.triggerprice ?? current.triggerPrice ?? 0),
      quantity: String(changes.quantity ?? raw.quantity ?? current.quantity),
      tradingsymbol: raw.tradingsymbol ?? current.symbol,
      symboltoken: raw.symboltoken,
      exchange: raw.exchange ?? current.exchange,
    };
    if (!body.symboltoken) throw new BadRequestException('The broker order does not contain an instrument token and cannot be modified safely');
    const d = await this.request('/rest/secure/angelbroking/order/v1/modifyOrder', session, (session.raw as any).apiKey, 'POST', body);
    return { brokerOrderId: orderId, status: 'MODIFY_REQUESTED', message: 'Angel One accepted the modify request; verify the updated order book status.', raw: d };
  }
  async cancelOrder(session: BrokerSession, orderId: string): Promise<BrokerOrderAck> {
    const d = await this.request('/rest/secure/angelbroking/order/v1/cancelOrder', session, (session.raw as any).apiKey, 'POST', { variety: 'NORMAL', orderid: orderId });
    return { brokerOrderId: orderId, status: 'CANCEL_REQUESTED', raw: d };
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
