import { Injectable, NotFoundException, ConflictException, NotImplementedException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as crypto from 'crypto';
import { BrokerAdapterFactory } from '../brokers/adapters/broker-adapter.factory';

const configuredKey = process.env.ENCRYPTION_KEY ?? 'nextrade-local-development-key-change-before-production';
const ENCRYPTION_KEY = /^[0-9a-fA-F]{64}$/.test(configuredKey)
  ? Buffer.from(configuredKey, 'hex')
  : crypto.createHash('sha256').update(configuredKey).digest();

function decrypt(value: string): string {
  const [ivHex, encrypted] = value.split(':');
  const decipher = crypto.createDecipheriv('aes-256-cbc', ENCRYPTION_KEY, Buffer.from(ivHex, 'hex'));
  return decipher.update(encrypted, 'hex', 'utf8') + decipher.final('utf8');
}

function encrypt(text: string): string {
  const iv = crypto.randomBytes(16);
  const cipher = crypto.createCipheriv('aes-256-cbc', ENCRYPTION_KEY, iv);
  let encrypted = cipher.update(text, 'utf8', 'hex');
  encrypted += cipher.final('hex');
  return iv.toString('hex') + ':' + encrypted;
}

function decryptProxyValue(value: string): string {
  if (!value || !value.includes(':')) {
    throw new Error('Stored proxy credential has an invalid encrypted format.');
  }
  const [ivHex, encrypted] = value.split(':');
  const decipher = crypto.createDecipheriv('aes-256-cbc', ENCRYPTION_KEY, Buffer.from(ivHex, 'hex'));
  return decipher.update(encrypted, 'hex', 'utf8') + decipher.final('utf8');
}

@Injectable()
export class BrokerAccountsService {
  constructor(private prisma: PrismaService, private adapters: BrokerAdapterFactory) {}

  private readonly safeSelect = {
    id: true, tenantId: true, brokerId: true, accountName: true, clientId: true,
    accountStatus: true, authStatus: true, connectionStatus: true, staticIp: true,
    lastLoginAt: true, createdAt: true, broker: true,
    groupAccounts: { include: { group: { select: { id: true, name: true, groupCode: true } } } },
    staticIpServer: { select: { id: true, planName: true, publicIpv4: true, status: true, routeStatus: true } },
  } as const;

  findBrokers(tenantId: string) {
    return this.prisma.brokers.findMany({
      where: { isEnabled: true, OR: [{ tenantId }, { tenantId: null }] },
      select: { id: true, code: true, name: true, displayName: true, authType: true, isEnabled: true },
      orderBy: { name: 'asc' },
    });
  }

  findAll(tenantId: string) {
    return this.prisma.brokerAccounts.findMany({
      where: { tenantId, deletedAt: null },
      select: this.safeSelect,
      orderBy: { createdAt: 'desc' },
    });
  }

  async findOne(id: string, tenantId: string) {
    const account = await this.prisma.brokerAccounts.findFirst({
      where: { id, tenantId, deletedAt: null },
      select: this.safeSelect,
    });
    if (!account) throw new NotFoundException('Broker account not found');
    return account;
  }

  async create(data: any, tenantId: string) {
    const broker = await this.prisma.brokers.findFirst({
      where: { id: data.brokerId, isEnabled: true, OR: [{ tenantId }, { tenantId: null }] },
    });
    if (!broker) throw new NotFoundException('Enabled broker not found in this tenant');
    if (broker.code === 'ANGELONE') {
      const ip = String(data.staticIp ?? '').trim();
      const parts = ip.split('.');
      if (parts.length !== 4 || parts.some((part) => !/^\d{1,3}$/.test(part) || Number(part) > 255)) {
        throw new ConflictException('A valid registered Primary Static Public IPv4 address is required for Angel One accounts');
      }
    }
    const existing = await this.prisma.brokerAccounts.findFirst({
      where: { tenantId, clientId: data.clientId, brokerId: data.brokerId, deletedAt: null },
    });
    if (existing) throw new ConflictException('Client ID already registered for this broker');

    const account = await this.prisma.brokerAccounts.create({
      data: {
        tenantId,
        brokerId: data.brokerId,
        accountName: data.accountName,
        clientId: data.clientId,
        staticIp: data.staticIp,
        encryptedApiKey: data.apiKey ? encrypt(data.apiKey) : null,
        encryptedApiSecret: (data.pin || data.apiSecret) ? encrypt(data.pin || data.apiSecret) : null,
        encryptedAccessToken: data.accessToken ? encrypt(data.accessToken) : null,
        encryptedRefreshToken: data.refreshToken ? encrypt(data.refreshToken) : null,
      },
      select: this.safeSelect,
    });
    return account;
  }

  async update(id: string, data: any, tenantId: string) {
    await this.findOne(id, tenantId);
    const updateData: any = {};
    for (const key of ['accountName', 'clientId', 'staticIp', 'accountStatus']) {
      if (data[key] !== undefined) updateData[key] = data[key];
    }
    if (data.apiKey) updateData.encryptedApiKey = encrypt(data.apiKey);
    if (data.apiSecret) updateData.encryptedApiSecret = encrypt(data.apiSecret);
    if (data.accessToken) updateData.encryptedAccessToken = encrypt(data.accessToken);
    if (data.refreshToken) updateData.encryptedRefreshToken = encrypt(data.refreshToken);
    return this.prisma.brokerAccounts.update({
      where: { id }, data: updateData, select: this.safeSelect,
    });
  }

  async remove(id: string, tenantId: string) {
    await this.findOne(id, tenantId);
    return this.prisma.brokerAccounts.update({
      where: { id }, data: { deletedAt: new Date(), accountStatus: 'INACTIVE' }, select: this.safeSelect,
    });
  }

  async credentialsMetadata(id: string, tenantId: string) {
    const account = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId, deletedAt: null } });
    if (!account) throw new NotFoundException('Broker account not found');
    return {
      id: account.id,
      clientId: account.clientId,
      hasApiKey: Boolean(account.encryptedApiKey),
      hasApiSecret: Boolean(account.encryptedApiSecret),
      hasAccessToken: Boolean(account.encryptedAccessToken),
      hasRefreshToken: Boolean(account.encryptedRefreshToken),
      authStatus: account.authStatus,
      connectionStatus: account.connectionStatus,
    };
  }

  async testConnection(id: string, tenantId: string, totp: string) {
    const account: any = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId, deletedAt: null }, include: { broker: true, staticIpServer: true } });
    if (!account) throw new NotFoundException('Broker account not found');
    if (account.staticIpServer && (account.staticIpServer.routeStatus !== 'READY' || account.staticIpServer.gatewayStatus !== 'READY')) {
      throw new ConflictException('A static IP is assigned, but its dedicated egress gateway and broker route are not both configured and verified. Broker login is blocked to prevent requests leaving through the wrong IP.');
    }
    if (account.broker.code !== 'ANGELONE') throw new NotImplementedException('Live connection is currently enabled for Angel One only');
    if (!account.encryptedApiKey || !account.encryptedApiSecret) throw new ConflictException('Save the Angel One API key and PIN before connecting');
    if (!/^\d{6}$/.test(String(totp ?? ''))) throw new ConflictException('Enter the current 6-digit authenticator TOTP');
    const adapter = this.adapters.getAdapter(account.broker.code);
    const session = await adapter.authenticate({ clientId: account.clientId, apiKey: decrypt(account.encryptedApiKey), password: decrypt(account.encryptedApiSecret), totp } as any);
    if(account.staticIpServer) {
      const route=account.staticIpServer;
      if(!route.ipVerifiedAt||route.gatewayStatus!=='READY'||route.routeStatus!=='READY') throw new ConflictException('Assigned static IP route is not verified and READY.');
      const publicIp = route.ipFamily === 'IPV4' ? route.publicIpv4 : route.publicIpv6;
      (session.raw as any).staticIpRoute={
        ipFamily:route.ipFamily??'IPV4',publicIp,
        proxyUrl:route.proxyHostEncrypted?`${route.proxyProtocol??'http'}://${encodeURIComponent(decryptProxyValue(route.proxyUsernameEncrypted))}:${encodeURIComponent(decryptProxyValue(route.proxyPasswordEncrypted))}@${decryptProxyValue(route.proxyHostEncrypted)}:${route.proxyPort}`:undefined,
      };
      if((route.ipFamily === 'IPV6' || route.ipFamily === 'BOTH')&&!publicIp) throw new ConflictException('Assigned IPv6 address is missing.');
    }
    const profile=await adapter.getProfile(session);
    await this.prisma.brokerAccounts.update({ where: { id }, data: {
      encryptedAccessToken: encrypt(session.accessToken),
      encryptedRefreshToken: session.refreshToken ? encrypt(session.refreshToken) : null,
      encryptedFeedToken: (session.raw as any)?.feedToken ? encrypt((session.raw as any).feedToken) : null,
      authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED', lastLoginAt: new Date(), accountStatus: 'ACTIVE',
    } });
    return { connected: true, profile, message: 'Angel One SmartAPI authenticated successfully' };
  }

  private angelOneSessionEndOfDay(reference: Date): Date {
    // SmartAPI sessions are documented to remain active until midnight.
    // Use India Standard Time for the Angel One trading session boundary.
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit',
    }).formatToParts(reference);
    const part = (type: string) => parts.find((item) => item.type === type)?.value ?? '';
    const midnightUtc = Date.UTC(Number(part('year')), Number(part('month')) - 1, Number(part('day'))) - (5.5 * 60 * 60 * 1000);
    return new Date(midnightUtc + 24 * 60 * 60 * 1000);
  }

  private jwtExpiry(token: string): Date | null {
    try {
      const payload = token.split('.')[1];
      if (!payload) return null;
      const normalized = payload.replace(/-/g, '+').replace(/_/g, '/');
      const decoded = JSON.parse(Buffer.from(normalized, 'base64').toString('utf8'));
      return typeof decoded.exp === 'number' ? new Date(decoded.exp * 1000) : null;
    } catch {
      return null;
    }
  }

  async getLiveSession(id: string, tenantId: string) {
    const account: any = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId, deletedAt: null }, include: { broker: true, staticIpServer: true } });
    if (!account) throw new NotFoundException('Broker account not found');
    if (account.staticIpServer && (account.staticIpServer.routeStatus !== 'READY' || account.staticIpServer.gatewayStatus !== 'READY')) {
      throw new ConflictException('A static IP is assigned, but its dedicated egress gateway and broker route are not both configured and verified. Broker API requests are blocked to prevent use of the wrong public IP.');
    }
    if (account.authStatus !== 'AUTHENTICATED' || !account.encryptedAccessToken || !account.encryptedApiKey) {
      throw new ConflictException('Connect this broker account before using live APIs');
    }

    const sessionEnd = account.lastLoginAt ? this.angelOneSessionEndOfDay(new Date(account.lastLoginAt)) : new Date(0);
    if (Date.now() >= sessionEnd.getTime()) {
      await this.prisma.brokerAccounts.update({
        where: { id },
        data: {
          authStatus: 'EXPIRED', connectionStatus: 'DISCONNECTED',
          encryptedAccessToken: null, encryptedRefreshToken: null, encryptedFeedToken: null,
        },
      });
      throw new ConflictException('Angel One daily session expired at midnight IST. Login again with the current TOTP.');
    }

    const adapter = this.adapters.getAdapter(account.broker.code);
    let session: any = {
      accessToken: decrypt(account.encryptedAccessToken),
      refreshToken: account.encryptedRefreshToken ? decrypt(account.encryptedRefreshToken) : undefined,
      clientId: account.clientId,
      raw:{
        apiKey:decrypt(account.encryptedApiKey),
        feedToken:account.encryptedFeedToken?decrypt(account.encryptedFeedToken):undefined,
        staticIpRoute:account.staticIpServer?{
          ipFamily:account.staticIpServer.ipFamily??'IPV4',
          publicIp:account.staticIpServer.ipFamily === 'IPV4' ? account.staticIpServer.publicIpv4 : account.staticIpServer.publicIpv6,
          proxyUrl:account.staticIpServer.proxyHostEncrypted?`${account.staticIpServer.proxyProtocol??'http'}://${encodeURIComponent(decryptProxyValue(account.staticIpServer.proxyUsernameEncrypted))}:${encodeURIComponent(decryptProxyValue(account.staticIpServer.proxyPasswordEncrypted))}@${decryptProxyValue(account.staticIpServer.proxyHostEncrypted)}:${account.staticIpServer.proxyPort}`:undefined,
        }:undefined,
      },
    };

    const jwtExpiry = this.jwtExpiry(session.accessToken);
    if (jwtExpiry && jwtExpiry.getTime() <= Date.now() + 60_000) {
      if (!session.refreshToken) {
        await this.prisma.brokerAccounts.update({ where: { id }, data: { authStatus: 'EXPIRED', connectionStatus: 'DISCONNECTED' } });
        throw new ConflictException('Angel One access token expired and no refresh token is available. Reconnect with TOTP.');
      }
      try {
        session = await adapter.refreshSession(session);
        await this.prisma.brokerAccounts.update({
          where: { id },
          data: {
            encryptedAccessToken: encrypt(session.accessToken),
            encryptedRefreshToken: session.refreshToken ? encrypt(session.refreshToken) : account.encryptedRefreshToken,
            encryptedFeedToken: session.raw?.feedToken ? encrypt(session.raw.feedToken) : account.encryptedFeedToken,
            authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED',
          },
        });
      } catch {
        await this.prisma.brokerAccounts.update({ where: { id }, data: { authStatus: 'EXPIRED', connectionStatus: 'DISCONNECTED' } });
        throw new ConflictException('Angel One session could not be refreshed. Login again with the current TOTP.');
      }
    }

    return { account, adapter, session };
  }
}
