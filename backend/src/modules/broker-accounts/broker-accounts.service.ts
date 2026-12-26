import { Injectable, NotFoundException, ConflictException, NotImplementedException, Logger, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as crypto from 'crypto';
import { isIP } from 'node:net';
import { BrokerAdapterFactory } from '../brokers/adapters/broker-adapter.factory';
import { BrokerStaticIpRoute } from '../brokers/adapters/broker-adapter.interface';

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


function generateTotp(secret: string, timestamp = Date.now()): string {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const normalized = String(secret ?? '').replace(/[\s=]/g, '').toUpperCase();
  if (!normalized || !/^[A-Z2-7]+$/.test(normalized)) {
    throw new Error('The saved TOTP secret is not a valid Base32 authenticator key.');
  }
  let bits = '';
  for (const char of normalized) bits += alphabet.indexOf(char).toString(2).padStart(5, '0');
  const bytes: number[] = [];
  for (let i = 0; i + 8 <= bits.length; i += 8) bytes.push(parseInt(bits.slice(i, i + 8), 2));
  const counter = BigInt(Math.floor(timestamp / 30000));
  const counterBuffer = Buffer.alloc(8);
  counterBuffer.writeBigUInt64BE(counter);
  const digest = crypto.createHmac('sha1', Buffer.from(bytes)).update(counterBuffer).digest();
  const offset = digest[digest.length - 1] & 0x0f;
  const binary = ((digest[offset] & 0x7f) << 24) | ((digest[offset + 1] & 0xff) << 16) |
    ((digest[offset + 2] & 0xff) << 8) | (digest[offset + 3] & 0xff);
  return String(binary % 1_000_000).padStart(6, '0');
}

function istDateParts(date: Date) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23', weekday: 'long',
  }).formatToParts(date);
  const get = (type: string) => parts.find((part) => part.type === type)?.value ?? '';
  return { year: Number(get('year')), month: Number(get('month')), day: Number(get('day')),
    hour: Number(get('hour')), minute: Number(get('minute')), weekday: get('weekday') };
}

function istStartOfDay(date: Date): Date {
  const p = istDateParts(date);
  return new Date(Date.UTC(p.year, p.month - 1, p.day) - 5.5 * 60 * 60 * 1000);
}

function decryptProxyValue(value: string): string {
  if (!value || !/^[0-9a-f]{32}:[0-9a-f]+$/i.test(value)) {
    throw new Error('Stored proxy credential has an invalid encrypted format.');
  }
  const [ivHex, encrypted] = value.split(':');
  if (encrypted.length % 32 !== 0) {
    throw new Error('Stored proxy credential has an invalid encrypted format.');
  }
  const decipher = crypto.createDecipheriv('aes-256-cbc', ENCRYPTION_KEY, Buffer.from(ivHex, 'hex'));
  return decipher.update(encrypted, 'hex', 'utf8') + decipher.final('utf8');
}

function createStaticIpRoute(server: {
  ipFamily: string;
  publicIpv4: string | null;
  publicIpv6: string | null;
  proxyProtocol: string | null;
  proxyHostEncrypted: string | null;
  proxyPort: number | null;
  proxyUsernameEncrypted: string | null;
  proxyPasswordEncrypted: string | null;
}): BrokerStaticIpRoute {
  const publicIp = server.ipFamily === 'IPV4' ? server.publicIpv4 : server.publicIpv6;
  if (!publicIp) throw new ConflictException(`Assigned ${server.ipFamily} address is missing.`);

  const route: BrokerStaticIpRoute = { ipFamily: server.ipFamily, publicIp };
  const proxyValues = [
    server.proxyHostEncrypted,
    server.proxyUsernameEncrypted,
    server.proxyPasswordEncrypted,
    server.proxyPort,
  ];
  if (proxyValues.some(Boolean)) {
    if (!server.proxyHostEncrypted || !server.proxyUsernameEncrypted ||
        !server.proxyPasswordEncrypted || !server.proxyPort) {
      throw new ConflictException('Assigned TrueIP proxy configuration is incomplete.');
    }
    const host = decryptProxyValue(server.proxyHostEncrypted);
    const proxyHost = isIP(host) === 6 ? `[${host}]` : host;
    const username = encodeURIComponent(decryptProxyValue(server.proxyUsernameEncrypted));
    const password = encodeURIComponent(decryptProxyValue(server.proxyPasswordEncrypted));
    route.proxyUrl = `${server.proxyProtocol ?? 'http'}://${username}:${password}@${proxyHost}:${server.proxyPort}`;
  }
  if (server.ipFamily !== 'IPV4' && !route.proxyUrl) {
    throw new ConflictException('Assigned IPv6 route has no configured TrueIP proxy.');
  }
  return route;
}

@Injectable()
export class BrokerAccountsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(BrokerAccountsService.name);
  private autoLoginTimer?: ReturnType<typeof setInterval>;
  private autoLoginRunning = false;
  constructor(private prisma: PrismaService, private adapters: BrokerAdapterFactory) {}

  private readonly safeSelect = {
    id: true, tenantId: true, brokerId: true, accountName: true, clientId: true, autoLogin: true,
    accountStatus: true, authStatus: true, connectionStatus: true, staticIp: true,
    lastLoginAt: true, createdAt: true, broker: true,
    groupAccounts: { include: { group: { select: { id: true, name: true, groupCode: true } } } },
    staticIpServer: { select: { id: true, planName: true, publicIpv4: true, publicIpv6: true, ipFamily: true, status: true, routeStatus: true } },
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
    const existing = await this.prisma.brokerAccounts.findFirst({
      where: { tenantId, clientId: data.clientId, brokerId: data.brokerId, deletedAt: null },
    });
    if (existing) throw new ConflictException('Client ID already registered for this broker');

    if (data.autoLogin && !data.totpSecret?.trim()) throw new ConflictException('Enter the authenticator TOTP secret key to enable automatic login');
    if (data.totpSecret?.trim() && !/^[A-Z2-7=\s]+$/i.test(data.totpSecret.trim())) throw new ConflictException('TOTP secret must be a valid Base32 authenticator key');

    const account = await this.prisma.brokerAccounts.create({
      data: {
        tenantId,
        brokerId: data.brokerId,
        accountName: data.accountName,
        clientId: data.clientId,
        encryptedApiKey: data.apiKey ? encrypt(data.apiKey) : null,
        encryptedApiSecret: (data.pin || data.apiSecret) ? encrypt(data.pin || data.apiSecret) : null,
        autoLogin: Boolean(data.autoLogin),
        encryptedTotpSecret: data.totpSecret?.trim() ? encrypt(data.totpSecret.trim()) : null,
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
    if (data.autoLogin !== undefined) updateData.autoLogin = Boolean(data.autoLogin);
    if (data.totpSecret !== undefined && String(data.totpSecret).trim()) {
      if (!/^[A-Z2-7=\s]+$/i.test(String(data.totpSecret).trim())) throw new ConflictException('TOTP secret must be a valid Base32 authenticator key');
      updateData.encryptedTotpSecret = encrypt(String(data.totpSecret).trim());
    }
    if (data.autoLogin === true && !data.totpSecret?.trim()) {
      const existing = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId }, select: { encryptedTotpSecret: true } });
      if (!existing?.encryptedTotpSecret) throw new ConflictException('Enter the authenticator TOTP secret key before enabling automatic login');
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
      autoLogin: Boolean(account.autoLogin),
      hasTotpSecret: Boolean(account.encryptedTotpSecret),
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
    if (account.staticIpServer && !account.staticIpServer.ipVerifiedAt) {
      throw new ConflictException('The assigned static IP route has not been verified.');
    }
    if (account.broker.code !== 'ANGELONE') throw new NotImplementedException('Live connection is currently enabled for Angel One only');
    if (!account.encryptedApiKey || !account.encryptedApiSecret) throw new ConflictException('Save the Angel One API key and PIN before connecting');
    if (!/^\d{6}$/.test(String(totp ?? ''))) throw new ConflictException('Enter the current 6-digit authenticator TOTP');
    const adapter = this.adapters.getAdapter(account.broker.code);
    const staticIpRoute = account.staticIpServer ? createStaticIpRoute(account.staticIpServer) : undefined;
    const session = await adapter.authenticate({
      clientId: account.clientId,
      apiKey: decrypt(account.encryptedApiKey),
      password: decrypt(account.encryptedApiSecret),
      totp,
      staticIpRoute,
    });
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


  onModuleInit() {
    this.autoLoginTimer = setInterval(() => { void this.runDailyAutoLogin(); }, 60_000);
    void this.runDailyAutoLogin();
  }

  onModuleDestroy() {
    if (this.autoLoginTimer) clearInterval(this.autoLoginTimer);
  }

  private async runDailyAutoLogin() {
    if (this.autoLoginRunning) return;
    const now = new Date();
    const local = istDateParts(now);
    const afterLoginWindowStart = local.hour > 8 || (local.hour === 8 && local.minute >= 45);
    if (!afterLoginWindowStart || local.hour >= 15 || ['Saturday', 'Sunday'].includes(local.weekday)) return;
    this.autoLoginRunning = true;
    try {
      const dayStart = istStartOfDay(now);
      const retryBefore = new Date(now.getTime() - 5 * 60_000);
      const accounts: any[] = await this.prisma.brokerAccounts.findMany({
        where: { autoLogin: true, encryptedTotpSecret: { not: null }, deletedAt: null, accountStatus: 'ACTIVE' },
        include: { broker: true, staticIpServer: true },
      });
      for (const account of accounts) {
        if (account.broker?.code !== 'ANGELONE' || !account.encryptedApiKey || !account.encryptedApiSecret) continue;
        if (account.lastLoginAt && new Date(account.lastLoginAt).getTime() >= dayStart.getTime()) continue;
        const claim = await this.prisma.brokerAccounts.updateMany({
          where: { id: account.id, autoLogin: true, OR: [{ autoLoginAttemptAt: null }, { autoLoginAttemptAt: { lt: retryBefore } }] },
          data: { autoLoginAttemptAt: now },
        });
        if (!claim.count) continue;
        try {
          const route = account.staticIpServer;
          if (!route || route.routeStatus !== 'READY' || route.gatewayStatus !== 'READY' || !route.ipVerifiedAt) {
            throw new Error('Automatic login skipped: assign and verify this account’s TrueIP route first.');
          }
          const adapter = this.adapters.getAdapter(account.broker.code);
          const session = await adapter.authenticate({
            clientId: account.clientId,
            apiKey: decrypt(account.encryptedApiKey),
            password: decrypt(account.encryptedApiSecret),
            totp: generateTotp(decrypt(account.encryptedTotpSecret), Date.now()),
            staticIpRoute: createStaticIpRoute(route),
          });
          await adapter.getProfile(session);
          await this.prisma.brokerAccounts.update({
            where: { id: account.id },
            data: {
              encryptedAccessToken: encrypt(session.accessToken),
              encryptedRefreshToken: session.refreshToken ? encrypt(session.refreshToken) : null,
              encryptedFeedToken: (session.raw as any)?.feedToken ? encrypt((session.raw as any).feedToken) : null,
              authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED',
              lastLoginAt: new Date(), accountStatus: 'ACTIVE',
            },
          });
          this.logger.log(`Daily automatic broker login succeeded for account ${account.id}`);
        } catch (error: any) {
          this.logger.warn(`Daily automatic broker login failed for account ${account.id}: ${error?.message ?? 'Broker authentication failed'}`);
        }
      }
    } catch (error: any) {
      this.logger.error(`Daily automatic broker login scheduler failed: ${error?.message ?? 'Unknown error'}`);
    } finally {
      this.autoLoginRunning = false;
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
        staticIpRoute:account.staticIpServer ? createStaticIpRoute(account.staticIpServer) : undefined,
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
