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
  NormalizedOrderRequest,
  OrderStatus,
} from '../broker-adapter.interface';

@Injectable()
export class AngelOneAdapter implements BrokerAdapter {
  readonly brokerCode = 'ANGELONE';
  private readonly logger = new Logger(AngelOneAdapter.name);

  // Official docs: https://smartapi.angelone.in/docs
  async authenticate(credentials: BrokerCredentials): Promise<BrokerSession> {
    // Angel One uses SmartAPI OAuth / API key + TOTP authentication per their docs.
    // Implement the exact auth flow from https://smartapi.angelone.in/docs
    throw new UnauthorizedException('Angel One authentication not yet wired to live credentials');
  }

  async refreshSession(session: BrokerSession): Promise<BrokerSession> {
    throw new UnauthorizedException('Angel One refresh not yet wired');
  }

  async getProfile(session: BrokerSession): Promise<BrokerProfile> {
    throw new UnauthorizedException('Angel One profile not yet wired');
  }

  async getFunds(session: BrokerSession): Promise<BrokerFunds> {
    throw new UnauthorizedException('Angel One funds not yet wired');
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

  async subscribeMarketData(
    session: BrokerSession,
    symbols: string[],
    onTick: (quote: BrokerQuote) => void,
  ): Promise<void> {
    // Angel One WebSocket per https://smartapi.angelone.in/docs
    this.logger.log(`Angel One subscribe market data: ${symbols.join(',')}`);
  }

  async placeOrder(session: BrokerSession, order: NormalizedOrderRequest): Promise<BrokerOrderAck> {
    // Angel One order placement per https://smartapi.angelone.in/docs
    throw new UnauthorizedException('Angel One placeOrder not yet wired to live credentials');
  }

  async modifyOrder(session: BrokerSession, orderId: string, changes: any): Promise<BrokerOrderAck> {
    throw new UnauthorizedException('Angel One modifyOrder not yet wired');
  }

  async cancelOrder(session: BrokerSession, orderId: string): Promise<BrokerOrderAck> {
    throw new UnauthorizedException('Angel One cancelOrder not yet wired');
  }

  async getOrderStatus(session: BrokerSession, orderId: string): Promise<BrokerOrderStatus> {
    throw new UnauthorizedException('Angel One getOrderStatus not yet wired');
  }

  async disconnect(session: BrokerSession): Promise<void> {
    this.logger.log('Angel One disconnect');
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
    return 'wss://smartapisocket.angelone.in/';
  }
}