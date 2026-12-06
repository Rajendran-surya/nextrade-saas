import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { isIP } from 'node:net';
import { PrismaService } from '../../database/prisma.service';

const SQUARE_BROTHERS_CHECKOUT =
  'https://www.squarebrothers.in/hosting/linux-vps-hosting';

const SQUARE_BROTHERS_PLANS = [
  { code: 'SB_LITE', name: 'Lite', monthlyPrice: 399, vcpu: 2, ramGb: 4, storageGb: 50, bandwidthTb: 10, dedicatedIpv4: 1 },
  { code: 'SB_PLUS', name: 'Plus', monthlyPrice: 549, vcpu: 4, ramGb: 8, storageGb: 100, bandwidthTb: 10, dedicatedIpv4: 1 },
  { code: 'SB_PREMIUM', name: 'Premium', monthlyPrice: 799, vcpu: 4, ramGb: 16, storageGb: 150, bandwidthTb: 10, dedicatedIpv4: 1 },
  { code: 'SB_POWER', name: 'Power', monthlyPrice: 1199, vcpu: 8, ramGb: 32, storageGb: 200, bandwidthTb: 10, dedicatedIpv4: 1 },
] as const;

@Injectable()
export class StaticIpService {
  constructor(private readonly prisma: PrismaService) {}

  getPlans() {
    return {
      provider: 'SQUARE_BROTHERS',
      providerName: 'Square Brothers',
      checkoutUrl: SQUARE_BROTHERS_CHECKOUT,
      currency: 'INR',
      gstPercent: 18,
      pricingCheckedAt: '2026-12-06',
      purchaseMode: 'MANUAL_PROVIDER_CHECKOUT',
      plans: SQUARE_BROTHERS_PLANS.map((plan) => ({
        ...plan,
        monthlyPriceWithGst: Number((plan.monthlyPrice * 1.18).toFixed(2)),
        ipDescription: 'One dedicated IPv4 is advertised as included with the VPS',
      })),
      notices: [
        'Square Brothers does not expose a verified self-service provisioning API in its public documentation. Purchase is completed on its website.',
        'A dedicated VPS IP is not yet an active NexTrade broker route. The VPS must be configured and its outbound IP verified first.',
        'Confirm with Square Brothers that unattended WireGuard or proxy gateway processes and outbound source-IP routing are permitted before purchase.',
      ],
    };
  }

  async listServers(tenantId: string) {
    return this.prisma.staticIpServers.findMany({
      where: { tenantId },
      include: {
        assignedBrokerAccount: {
          select: {
            id: true,
            accountName: true,
            clientId: true,
            staticIp: true,
            broker: { select: { code: true, name: true } },
          },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async createPurchaseRequest(tenantId: string, planCode: string) {
    const plan = SQUARE_BROTHERS_PLANS.find((item) => item.code === planCode);
    if (!plan) throw new BadRequestException('Choose a valid Square Brothers VPS plan');

    const server = await this.prisma.staticIpServers.create({
      data: {
        tenantId,
        provider: 'SQUARE_BROTHERS',
        planCode: plan.code,
        planName: plan.name,
        monthlyPrice: plan.monthlyPrice,
        currency: 'INR',
        status: 'AWAITING_PURCHASE',
        routeStatus: 'NOT_CONFIGURED',
        notes: 'Purchase must be completed manually on the Square Brothers website. No payment has been made by NexTrade.',
      },
    });

    return {
      server,
      checkoutUrl: SQUARE_BROTHERS_CHECKOUT,
      paymentStatus: 'NOT_PAID',
      message: 'Purchase request created in NexTrade only. Complete checkout with Square Brothers, then register the VPS public IPv4 here.',
    };
  }

  async registerProvisionedServer(
    id: string,
    tenantId: string,
    input: { publicIpv4: string; externalOrderRef?: string; notes?: string },
  ) {
    const server = await this.findServer(id, tenantId);
    const publicIpv4 = String(input.publicIpv4 ?? '').trim();
    if (isIP(publicIpv4) !== 4) {
      throw new BadRequestException('Enter the VPS public IPv4 address (IPv4 only)');
    }
    if (server.status === 'CANCELLED') {
      throw new ConflictException('A cancelled server request cannot be provisioned');
    }

    try {
      return await this.prisma.staticIpServers.update({
        where: { id },
        data: {
          publicIpv4,
          externalOrderRef: input.externalOrderRef?.trim() || null,
          notes: input.notes?.trim() || server.notes,
          status: 'PROVISIONED',
          ipVerifiedAt: null,
          routeStatus: 'NOT_CONFIGURED',
        },
      });
    } catch (error: any) {
      if (error?.code === 'P2002') {
        throw new ConflictException('This public IPv4 is already registered to another NexTrade server');
      }
      throw error;
    }
  }

  async verifyServerIp(id: string, tenantId: string, observedIpv4: string) {
    const server = await this.findServer(id, tenantId);
    const observed = String(observedIpv4 ?? '').trim();
    if (!server.publicIpv4) throw new ConflictException('Register the VPS public IPv4 before verification');
    if (isIP(observed) !== 4) throw new BadRequestException('Enter the IPv4 reported by the VPS verification command');
    if (observed !== server.publicIpv4) {
      throw new ConflictException('The VPS-reported outgoing IPv4 does not match the registered server IPv4');
    }
    return this.prisma.staticIpServers.update({
      where: { id },
      data: { ipVerifiedAt: new Date(), status: 'IP_VERIFIED' },
    });
  }

  async assignServer(id: string, tenantId: string, brokerAccountId: string) {
    const server = await this.findServer(id, tenantId);
    if (!server.publicIpv4 || !server.ipVerifiedAt || server.status !== 'IP_VERIFIED') {
      throw new ConflictException('Verify the VPS public IPv4 before assigning it to a broker account');
    }
    if (server.assignedBrokerAccountId) {
      throw new ConflictException('This VPS is already assigned to a broker account');
    }
    const account = await this.prisma.brokerAccounts.findFirst({
      where: { id: brokerAccountId, tenantId, deletedAt: null },
      include: { broker: true, staticIpServer: true },
    });
    if (!account) throw new NotFoundException('Broker account not found in this tenant');
    if (account.staticIpServer) {
      throw new ConflictException('This broker account already has a Square Brothers VPS assigned');
    }
    if (account.staticIp && account.staticIp !== server.publicIpv4) {
      throw new ConflictException('This broker account already has a different static IP saved. Remove or update that IP before assigning this VPS.');
    }

    return this.prisma.$transaction(async (tx) => {
      const assigned = await tx.staticIpServers.update({
        where: { id },
        data: {
          assignedBrokerAccountId: brokerAccountId,
          status: 'ASSIGNED',
          routeStatus: 'NOT_CONFIGURED',
        },
      });
      await tx.brokerAccounts.update({
        where: { id: brokerAccountId },
        data: { staticIp: server.publicIpv4 },
      });
      return assigned;
    });
  }

  async unassignServer(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (!server.assignedBrokerAccountId) {
      throw new ConflictException('This VPS is not assigned');
    }
    return this.prisma.$transaction(async (tx) => {
      await tx.brokerAccounts.updateMany({
        where: { id: server.assignedBrokerAccountId!, tenantId },
        data: { staticIp: null },
      });
      return tx.staticIpServers.update({
        where: { id },
        data: { assignedBrokerAccountId: null, status: 'IP_VERIFIED', routeStatus: 'NOT_CONFIGURED' },
      });
    });
  }

  async cancelRequest(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (server.assignedBrokerAccountId) {
      throw new ConflictException('Unassign the VPS before cancelling its NexTrade record');
    }
    if (server.status === 'ASSIGNED') throw new ConflictException('Assigned VPS cannot be cancelled');
    return this.prisma.staticIpServers.update({
      where: { id },
      data: { status: 'CANCELLED' },
    });
  }

  private async findServer(id: string, tenantId: string) {
    const server = await this.prisma.staticIpServers.findFirst({ where: { id, tenantId } });
    if (!server) throw new NotFoundException('Static IP server record not found');
    return server;
  }
}
