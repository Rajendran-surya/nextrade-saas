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

@Injectable()
export class BrokerAccountsService {
  constructor(private prisma: PrismaService, private adapters: BrokerAdapterFactory) {}

  private readonly safeSelect = {
    id: true, tenantId: true, brokerId: true, accountName: true, clientId: true,
    accountStatus: true, authStatus: true, connectionStatus: true, staticIp: true,
    lastLoginAt: true, createdAt: true, broker: true,
    groupAccounts: { include: { group: { select: { id: true, name: true, groupCode: true } } } },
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
    const account: any = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId, deletedAt: null }, include: { broker: true } });
    if (!account) throw new NotFoundException('Broker account not found');
    if (account.broker.code !== 'ANGELONE') throw new NotImplementedException('Live connection is currently enabled for Angel One only');
    if (!account.encryptedApiKey || !account.encryptedApiSecret) throw new ConflictException('Save the Angel One API key and PIN before connecting');
    if (!/^\d{6}$/.test(String(totp ?? ''))) throw new ConflictException('Enter the current 6-digit authenticator TOTP');
    const adapter = this.adapters.getAdapter(account.broker.code);
    const session = await adapter.authenticate({ clientId: account.clientId, apiKey: decrypt(account.encryptedApiKey), password: decrypt(account.encryptedApiSecret), totp } as any);
    const profile = await adapter.getProfile(session);
    await this.prisma.brokerAccounts.update({ where: { id }, data: {
      encryptedAccessToken: encrypt(session.accessToken),
      encryptedRefreshToken: session.refreshToken ? encrypt(session.refreshToken) : null,
      encryptedFeedToken: (session.raw as any)?.feedToken ? encrypt((session.raw as any).feedToken) : null,
      authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED', lastLoginAt: new Date(), accountStatus: 'ACTIVE',
    } });
    return { connected: true, profile, message: 'Angel One SmartAPI authenticated successfully' };
  }

  async getLiveSession(id: string, tenantId: string) {
    const account: any = await this.prisma.brokerAccounts.findFirst({ where: { id, tenantId, deletedAt: null }, include: { broker: true } });
    if (!account) throw new NotFoundException('Broker account not found');
    if (account.authStatus !== 'AUTHENTICATED' || !account.encryptedAccessToken || !account.encryptedApiKey) throw new ConflictException('Connect this broker account before using live APIs');
    return { account, adapter: this.adapters.getAdapter(account.broker.code), session: {
      accessToken: decrypt(account.encryptedAccessToken), refreshToken: account.encryptedRefreshToken ? decrypt(account.encryptedRefreshToken) : undefined,
      clientId: account.clientId, raw: { apiKey: decrypt(account.encryptedApiKey), feedToken: account.encryptedFeedToken ? decrypt(account.encryptedFeedToken) : undefined },
    } };
  }
}
