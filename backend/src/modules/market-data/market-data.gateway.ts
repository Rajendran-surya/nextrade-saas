import {
  Logger, OnModuleDestroy,
} from '@nestjs/common';
import {
  ConnectedSocket, OnGatewayConnection, OnGatewayDisconnect,
  WebSocketGateway,
} from '@nestjs/websockets';
import { JwtService } from '@nestjs/jwt';
import { Socket } from 'socket.io';
import { MarketDataService } from './market-data.service';

@WebSocketGateway({
  namespace: '/market-data',
  cors: { origin: true, credentials: true },
})
export class MarketDataGateway implements OnGatewayConnection, OnGatewayDisconnect, OnModuleDestroy {
  private readonly logger = new Logger(MarketDataGateway.name);
  private readonly clients = new Set<Socket>();

  constructor(
    private readonly jwt: JwtService,
    private readonly marketData: MarketDataService,
  ) {}

  async handleConnection(@ConnectedSocket() client: Socket) {
    this.clients.add(client);
    try {
      const authToken = String(client.handshake.auth?.token ?? '').replace(/^Bearer\s+/i, '');
      if (!authToken) throw new Error('Authentication token is required');
      const payload = await this.jwt.verifyAsync(authToken);
      const tenantId = String(payload.tenantId ?? '');
      if (!payload.sub || !tenantId) throw new Error('The session does not contain a valid tenant identity');
      client.data.tenantId = tenantId;
      client.data.userId = String(payload.sub);
      const unsubscribe = await this.marketData.subscribeIndexTicks(
        tenantId,
        (tick) => { if (client.connected) client.emit('market.tick', tick); },
        (status) => { if (client.connected) client.emit('market.status', status); },
      );
      client.data.unsubscribeMarketData = unsubscribe;
      client.emit('market.status', { status: 'CONNECTING', provider: 'ANGELONE', message: 'Opening live index feed' });
    } catch (error: any) {
      client.emit('market.status', {
        status: 'UNAVAILABLE',
        message: error?.message ?? 'Unable to authenticate market data stream',
      });
      client.disconnect(true);
    }
  }

  handleDisconnect(@ConnectedSocket() client: Socket) {
    this.clients.delete(client);
    const unsubscribe = client.data?.unsubscribeMarketData;
    if (typeof unsubscribe === 'function') unsubscribe();
  }

  onModuleDestroy() {
    for (const client of this.clients) client.disconnect(true);
    this.clients.clear();
  }
}
