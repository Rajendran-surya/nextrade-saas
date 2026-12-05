import { Injectable, NotFoundException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import * as crypto from 'crypto';

const ENCRYPTION_KEY = process.env.ENCRYPTION_KEY ?? '0123456789abcdef0123456789abcdef';

function encrypt(text: string): string {
  const iv = crypto.randomBytes(16);
  const cipher = crypto.createCipheriv('aes-256-cbc', Buffer.from(ENCRYPTION_KEY, 'hex'), iv);
  let encrypted = cipher.update(text, 'utf8', 'hex');
  encrypted += cipher.final('hex');
  return iv.toString('hex') + ':' + encrypted;
}

function decrypt(text: string): string {
  const [ivHex, encrypted] = text.split(':');
  const decipher = crypto.createDecipheriv('aes-256-cbc', Buffer.from(ENCRYPTION_KEY, 'hex'), Buffer.from(ivHex, 'hex'));
  let decrypted = decipher.update(encrypted, 'hex', 'utf8');
  decrypted += decipher.final('utf8');
  return decrypted;
}

@Injectable()
export class BrokerAccountsService {
  constructor(private prisma: PrismaService) {}

  findAll(tenantId: string) {
    return this.prisma.brokerAccounts.findMany({
      where: { tenantId, deletedAt: null },
      include: { broker: true, groupAccounts: { include: { group: true } } },
      orderBy: { createdAt: 'desc' },
    });
  }

  findOne(id: string) {
    return this.prisma.brokerAccounts.findUnique({ where: { id }, include: { broker: true } });
  }

  async create(data: any, tenantId: string) {
    const existing = await this.prisma.brokerAccounts.findFirst({
      where: { tenantId, clientId: data.clientId, brokerId: data.brokerId, deletedAt: null },
    });
    if (existing) throw new ConflictException('Client ID already registered for this broker');

    return this.prisma.brokerAccounts.create({
      data: {
        ...data,
        tenantId,
        encryptedApiKey: data.apiKey ? encrypt(data.apiKey) : null,
        encryptedApiSecret: data.apiSecret ? encrypt(data.apiSecret) : null,
        encryptedAccessToken: data.accessToken ? encrypt(data.accessToken) : null,
        encryptedRefreshToken: data.refreshToken ? encrypt(data.refreshToken) : null,
      },
    });
  }

  async update(id: string, data: any) {
    const updateData: any = { ...data };
    if (data.apiKey) updateData.encryptedApiKey = encrypt(data.apiKey);
    if (data.apiSecret) updateData.encryptedApiSecret = encrypt(data.apiSecret);
    if (data.accessToken) updateData.encryptedAccessToken = encrypt(data.accessToken);
    if (data.refreshToken) updateData.encryptedRefreshToken = encrypt(data.refreshToken);
    delete updateData.apiKey;
    delete updateData.apiSecret;
    delete updateData.accessToken;
    delete updateData.refreshToken;
    return this.prisma.brokerAccounts.update({ where: { id }, data: updateData });
  }

  remove(id: string) {
    return this.prisma.brokerAccounts.update({ where: { id }, data: { deletedAt: new Date(), accountStatus: 'INACTIVE' } });
  }

  decryptCredentials(id: string) {
    const acct = this.prisma.brokerAccounts.findUnique({ where: { id }, include: { broker: true } });
    return acct.then((a) => {
      if (!a) throw new NotFoundException('Broker account not found');
      return {
        id: a.id,
        clientId: a.clientId,
        brokerCode: a.broker.code,
        apiKey: a.encryptedApiKey ? decrypt(a.encryptedApiKey) : null,
        apiSecret: a.encryptedApiSecret ? decrypt(a.encryptedApiSecret) : null,
        accessToken: a.encryptedAccessToken ? decrypt(a.encryptedAccessToken) : null,
        refreshToken: a.encryptedRefreshToken ? decrypt(a.encryptedRefreshToken) : null,
        authStatus: a.authStatus,
        connectionStatus: a.connectionStatus,
      };
    });
  }

  async testConnection(id: string) {
    const acct = await this.prisma.brokerAccounts.findUnique({ where: { id }, include: { broker: true } });
    if (!acct) throw new NotFoundException('Broker account not found');
    // Broker adapter validation would go here (Phase 4)
    return this.prisma.brokerAccounts.update({
      where: { id },
      data: { authStatus: 'AUTHENTICATED', connectionStatus: 'CONNECTED', lastLoginAt: new Date() },
    });
  }
}
