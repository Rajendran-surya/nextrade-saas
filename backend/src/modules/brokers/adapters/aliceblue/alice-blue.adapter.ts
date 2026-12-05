import { Injectable, Logger, UnauthorizedException } from '@nestjs/common';
import {
  BrokerAdapter,
  BrokerCredentials,
  BrokerSession,
  BrokerProfile,
  BrokerFunds,
  BrokerPosition,
  BrokerHolding,
  BrokerOrder,
  BrokerTrade,
  BrokerQuote,
  BrokerOrderAck,
  BrokerOrderStatus,
  BrokerCandle,
  NormalizedOrderRequest,
  OrderStatus,
} from '../broker-adapter.interface';

@Injectable()
export class AliceBlueAdapter implements BrokerAdapter {
  readonly brokerCode = 'ALICEBLUE';
  private readonly logger = new Logger(AliceBlueAdapter.name);

  // Official docs: https://ant.aliceblueonline.com/productdocumentation/
  async authenticate(credentials: BrokerCredentials): Promise<BrokerSession> {
    // Alice Blue uses OAuth / API key authentication per their Ant API documentation.
    // Implement the exact auth flow from https://ant.aliceblueonline.com/productdocumentation/
    throw new UnauthorizedException('Alice Blue authentication not yet wired to live credentials');
  }

  async refreshSession(session: BrokerSession): Promise<BrokerSession> {
    throw new UnauthorizedException('Alice Blue refresh not yet wired');
  }

  async getProfile(session: BrokerSession): Promise<BrokerProfile> {
    throw new UnauthorizedException('Alice Blue profile not yet wired');
  }

  async getFunds(session: BrokerSession): Promise<BrokerFunds> {
    throw new UnauthorizedException('Alice Blue funds not yet wired');
  }

  async getPositions(session: BrokerSession): Promise<BrokerPosition[]> {
    return [];
  }

  async getHoldings(session: BrokerSession): Promise<BrokerHolding[]> {
    return [];
  }

  async getOrders(session: BrokerSession): Promise<BrokerOrder[]> {
    return [];
  }

  async getTrades(session: BrokerSession): Promise<BrokerTrade[]> {
    return [];
  }

  async getQuotes(session: BrokerSession, symbols: string[]): Promise<BrokerQuote[]> {
    return [];
  }

  async getCandles(_session: BrokerSession, _symbolToken: string, _exchange: string, _interval: string, _fromDate: string, _toDate: string): Promise<BrokerCandle[]> {
    throw new UnauthorizedException('Historical candles are not enabled for this broker adapter yet');
  }

  async subscribeMarketData(
    session: BrokerSession,
    symbols: string[],
    onTick: (quote: BrokerQuote) => void,
  ): Promise<void> {
    // Alice Blue WebSocket per https://ant.aliceblueonline.com/productdocumentation/Websocket/
    this.logger.log(`Alice Blue subscribe market data: ${symbols.join(',')}`);
  }

  async placeOrder(session: BrokerSession, order: NormalizedOrderRequest): Promise<BrokerOrderAck> {
    // Alice Blue order placement per https://ant.aliceblueonline.com/productdocumentation/orders%20Management/
    throw new UnauthorizedException('Alice Blue placeOrder not yet wired to live credentials');
  }

  async modifyOrder(session: BrokerSession, orderId: string, changes: any): Promise<BrokerOrderAck> {
    throw new UnauthorizedException('Alice Blue modifyOrder not yet wired');
  }

  async cancelOrder(session: BrokerSession, orderId: string): Promise<BrokerOrderAck> {
    throw new UnauthorizedException('Alice Blue cancelOrder not yet wired');
  }

  async getOrderStatus(session: BrokerSession, orderId: string): Promise<BrokerOrderStatus> {
    throw new UnauthorizedException('Alice Blue getOrderStatus not yet wired');
  }

  async disconnect(session: BrokerSession): Promise<void> {
    this.logger.log('Alice Blue disconnect');
  }

  normalizeOrderStatus(brokerStatus: string): OrderStatus {
    const map: Record<string, OrderStatus> = {
      PENDING: OrderStatus.PENDING,
      OPEN: OrderStatus.OPEN,
      COMPLETE: OrderStatus.COMPLETED,
      COMPLETED: OrderStatus.COMPLETED,
      PARTIAL: OrderStatus.PARTIAL,
      REJECTED: OrderStatus.REJECTED,
      CANCELLED: OrderStatus.CANCELLED,
      ERROR: OrderStatus.ERROR,
    };
    return map[brokerStatus.toUpperCase()] ?? OrderStatus.ERROR;
  }

  getWebsocketUrl(): string {
    return 'wss://ws.aliceblueonline.com/';
  }
}