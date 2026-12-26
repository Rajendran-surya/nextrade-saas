export interface BrokerStaticIpRoute {
  ipFamily: string;
  publicIp: string;
  proxyUrl?: string;
}

export interface BrokerCredentials {
  apiKey?: string;
  apiSecret?: string;
  accessToken?: string;
  refreshToken?: string;
  clientId?: string;
  password?: string;
  totp?: string;
  staticIpRoute?: BrokerStaticIpRoute;
}

export interface BrokerSession {
  accessToken: string;
  refreshToken?: string;
  expiresAt?: Date;
  clientId?: string;
  raw?: any;
}

export interface BrokerProfile {
  clientId: string;
  name: string;
  email?: string;
  brokerCode: string;
  raw: any;
}

export interface BrokerFunds {
  availableCash: number;
  marginUsed: number;
  marginAvailable: number;
  raw: any;
}

export interface BrokerPosition {
  symbol: string;
  exchange: string;
  productType: string;
  quantity: number;
  averagePrice: number;
  ltp: number;
  unrealizedPnl: number;
  raw: any;
}

export interface BrokerHolding {
  symbol: string;
  exchange: string;
  quantity: number;
  averagePrice: number;
  ltp: number;
  pnl: number;
  raw: any;
}

export interface BrokerOrder {
  brokerOrderId: string;
  clientOrderId?: string;
  symbol: string;
  exchange: string;
  transactionType: 'BUY' | 'SELL';
  orderType: string;
  productType: string;
  quantity: number;
  price?: number;
  triggerPrice?: number;
  filledQuantity: number;
  averagePrice?: number;
  status: string;
  brokerStatus: string;
  placedAt?: Date;
  raw: any;
}

export interface BrokerTrade {
  brokerTradeId: string;
  orderId: string;
  symbol: string;
  exchange: string;
  transactionType: 'BUY' | 'SELL';
  quantity: number;
  price: number;
  tradedAt: Date;
  raw: any;
}

export interface BrokerCandle { timestamp: string; open: number; high: number; low: number; close: number; volume: number; }

export interface BrokerQuote {
  symbol: string;
  exchange: string;
  ltp: number;
  bid: number;
  ask: number;
  change: number;
  changePercent: number;
  timestamp: Date;
  raw: any;
}

export interface BrokerOrderAck {
  brokerOrderId?: string;
  clientOrderId?: string;
  status: string;
  message?: string;
  raw: any;
}

export interface BrokerOrderStatus {
  brokerOrderId: string;
  status: string;
  brokerStatus: string;
  filledQuantity: number;
  averagePrice?: number;
  raw: any;
}

export enum OrderStatus {
  PENDING = 'PENDING',
  OPEN = 'OPEN',
  COMPLETED = 'COMPLETED',
  PARTIAL = 'PARTIAL',
  REJECTED = 'REJECTED',
  CANCELLED = 'CANCELLED',
  ERROR = 'ERROR',
}

export interface NormalizedOrderRequest {
  symbol: string;
  exchange: string;
  transactionType: 'BUY' | 'SELL';
  orderType: string;
  productType: string;
  quantity: number;
  price?: number;
  triggerPrice?: number;
  clientOrderId?: string;
  disclosedQuantity?: number;
  validity?: string;
}

export interface BrokerAdapter {
  readonly brokerCode: string;
  authenticate(credentials: BrokerCredentials): Promise<BrokerSession>;
  refreshSession(session: BrokerSession): Promise<BrokerSession>;
  getProfile(session: BrokerSession): Promise<BrokerProfile>;
  getFunds(session: BrokerSession): Promise<BrokerFunds>;
  getPositions(session: BrokerSession): Promise<BrokerPosition[]>;
  getHoldings(session: BrokerSession): Promise<BrokerHolding[]>;
  getOrders(session: BrokerSession): Promise<BrokerOrder[]>;
  getTrades(session: BrokerSession): Promise<BrokerTrade[]>;
  getQuotes(session: BrokerSession, symbols: string[]): Promise<BrokerQuote[]>;
  getMarketDepth?(session: BrokerSession, symbol: string, exchange: string, token: string): Promise<any>;
  getCandles(session: BrokerSession, symbolToken: string, exchange: string, interval: string, fromDate: string, toDate: string): Promise<BrokerCandle[]>;
  subscribeMarketData(
    session: BrokerSession,
    symbols: string[],
    onTick: (quote: BrokerQuote) => void,
  ): Promise<void>;
  placeOrder(session: BrokerSession, order: NormalizedOrderRequest): Promise<BrokerOrderAck>;
  modifyOrder(session: BrokerSession, orderId: string, changes: any): Promise<BrokerOrderAck>;
  cancelOrder(session: BrokerSession, orderId: string): Promise<BrokerOrderAck>;
  getOrderStatus(session: BrokerSession, orderId: string): Promise<BrokerOrderStatus>;
  disconnect(session: BrokerSession): Promise<void>;
  normalizeOrderStatus(brokerStatus: string): OrderStatus;
  getWebsocketUrl(): string;
}