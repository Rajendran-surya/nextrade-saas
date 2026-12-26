import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { isIP } from 'node:net';
import { PrismaService } from '../../database/prisma.service';
import { E2ENetworksClient } from './e2e-networks.client';
import { RazorpayPaymentClient } from './razorpay-payment.client';

@Injectable()
export class StaticIpService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly e2e: E2ENetworksClient,
    private readonly razorpay: RazorpayPaymentClient,
  ) {}

  async getPlans() {
    const plans = await this.e2e.listUbuntuPlans();
    const ipMonthlyPaise = 19900;
    const gstPercent = 18;
    return {
      provider: 'E2E_NETWORKS',
      providerName: 'E2E Networks',
      region: process.env.E2E_REGION || 'Chennai',
      currency: 'INR',
      gstPercent,
      reservedIpv4MonthlyPrice: 199,
      pricingSource: 'Live E2E MyAccount OS plan catalogue plus published reserved IPv4 price',
      purchaseMode: 'RAZORPAY_PAYMENT_LINK',
      billingNote: 'Checkout covers the first month only. Monthly renewals are not auto-collected by this integration.',
      plans: plans.map((plan: any) => {
        const serverPaise = Number(plan.monthlyPricePaise);
        const subtotalPaise = serverPaise + ipMonthlyPaise;
        const totalPaise = Math.round(subtotalPaise * (1 + gstPercent / 100));
        return {
          code: plan.plan,
          name: plan.name || plan.skuName,
          plan: plan.plan,
          image: plan.image,
          imageId: plan.imageId,
          vcpu: plan.cpu,
          ramGb: plan.ramGb,
          storageGb: plan.diskGb,
          serverMonthlyPrice: serverPaise / 100,
          reservedIpv4MonthlyPrice: 199,
          subtotal: subtotalPaise / 100,
          gst: (totalPaise - subtotalPaise) / 100,
          firstMonthTotal: totalPaise / 100,
          region: plan.region,
        };
      }),
      notices: [
        'A funded E2E Networks account with a WRITE-enabled API token is required.',
        'The first month is collected through NexTrade checkout. E2E provider infrastructure credits are billed separately to the NexTrade provider account.',
        'A server is not marked READY until provider provisioning, reserved IPv4 attachment, and the dedicated egress gateway have been verified.',
      ],
    };
  }

  async listServers(tenantId: string) {
    return this.prisma.staticIpServers.findMany({
      where: { tenantId },
      include: {
        assignedBrokerAccount: {
          select: {
            id: true, accountName: true, clientId: true, staticIp: true,
            broker: { select: { code: true, name: true } },
          },
        },
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async registerExternalIp(
    tenantId: string,
    input: { provider: string; publicIpv4: string; serviceReference?: string; notes?: string },
  ) {
    const provider = String(input?.provider ?? '').trim().slice(0, 80);
    const publicIpv4 = String(input?.publicIpv4 ?? '').trim();
    const serviceReference = String(input?.serviceReference ?? '').trim().slice(0, 120);
    const notes = String(input?.notes ?? '').trim().slice(0, 1000);
    if (!provider) throw new BadRequestException('Enter the static IP provider name.');
    if (isIP(publicIpv4) !== 4) throw new BadRequestException('Enter a valid IPv4 address.');
    const octets = publicIpv4.split('.').map(Number);
    if (octets[0] === 10 || octets[0] === 127 || octets[0] === 0 ||
        (octets[0] === 169 && octets[1] === 254) ||
        (octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31) ||
        (octets[0] === 192 && octets[1] === 168) || octets[0] >= 224) {
      throw new BadRequestException('Enter a public IPv4 address, not a private or reserved address.');
    }
    try {
      return await this.prisma.staticIpServers.create({
        data: {
          tenantId,
          provider,
          planCode: 'EXTERNAL',
          planName: 'Externally purchased static IPv4',
          monthlyPrice: '0.00',
          currency: 'INR',
          status: 'PROVISIONED',
          publicIpv4,
          externalOrderRef: serviceReference || null,
          paymentStatus: 'NOT_APPLICABLE',
          gatewayStatus: 'NOT_CONFIGURED',
          routeStatus: 'NOT_CONFIGURED',
          notes: notes || 'Registered manually. Configure and verify the actual egress gateway before broker use.',
        },
      });
    } catch (error: any) {
      if (error?.code === 'P2002') throw new ConflictException('This public IPv4 address is already registered.');
      throw error;
    }
  }

  async createPurchaseRequest(
    tenantId: string,
    userId: string,
    input: { planCode: string; phone: string },
  ) {
    const planCode = String(input?.planCode ?? '').trim();
    if (!process.env.E2E_GATEWAY_SSH_PUBLIC_KEY?.trim()) {
      throw new ServiceUnavailableException('E2E_GATEWAY_SSH_PUBLIC_KEY is required before checkout. Configure the dedicated gateway SSH key first; no customer payment has been requested.');
    }
    const phoneInput = String(input?.phone ?? '').replace(/\D/g, '');
    const phone = phoneInput.startsWith('91') && phoneInput.length === 12 ? phoneInput.slice(2) : phoneInput;
    if (!/^\+?[1-9]\d{9,14}$/.test(phone)) {
      throw new BadRequestException('Enter a valid mobile number with country code.');
    }
    const plans = await this.e2e.listUbuntuPlans();
    const plan = plans.find((item: any) => item.plan === planCode);
    if (!plan) throw new BadRequestException('This E2E plan is no longer available. Refresh the plan catalogue.');

    const user = await this.prisma.users.findFirst({
      where: { id: userId, tenantId },
      select: { email: true, firstName: true, lastName: true },
    });
    if (!user?.email) throw new ConflictException('A valid email address is required on your NexTrade profile before checkout.');

    const subtotalPaise = Number(plan.monthlyPricePaise) + 19900;
    const amountPaise = Math.round(subtotalPaise * 1.18);
    if (!Number.isSafeInteger(amountPaise) || amountPaise < 100) {
      throw new ServiceUnavailableException('E2E returned an invalid plan price. Checkout has not been created.');
    }

    const referenceId = randomUUID().replace(/-/g, '').slice(0, 20);
    const monthlyPrice = (subtotalPaise / 100).toFixed(2);
    const server = await this.prisma.staticIpServers.create({
      data: {
        tenantId,
        provider: 'E2E_NETWORKS',
        planCode: plan.plan,
        planName: plan.name || plan.skuName,
        monthlyPrice,
        currency: 'INR',
        status: 'AWAITING_PAYMENT',
        paymentGateway: 'RAZORPAY',
        paymentReferenceId: referenceId,
        paymentStatus: 'CREATED',
        providerRegion: process.env.E2E_REGION || 'Chennai',
        gatewayStatus: 'NOT_CONFIGURED',
        notes: 'Waiting for Razorpay payment confirmation. No E2E resource has been created yet.',
      },
    });

    try {
      const callbackUrl = process.env.RAZORPAY_CALLBACK_URL?.trim();
      if (!callbackUrl) throw new ServiceUnavailableException('Set RAZORPAY_CALLBACK_URL to the public NexTrade payment callback endpoint.');
      const link = await this.razorpay.createPaymentLink({
        amountPaise,
        referenceId,
        description: `NexTrade ${plan.name || plan.skuName} VPS + reserved IPv4 (first month)`,
        customer: {
          name: [user.firstName, user.lastName].filter(Boolean).join(' ') || user.email,
          email: user.email,
          contact: phone,
        },
        callbackUrl,
      });
      const updated = await this.prisma.staticIpServers.update({
        where: { id: server.id },
        data: { paymentLinkId: link.paymentLinkId, notes: 'Razorpay payment link created. Provisioning starts only after payment is verified as paid.' },
      });
      return {
        server: updated,
        checkoutUrl: link.shortUrl,
        paymentStatus: link.status,
        amount: amountPaise / 100,
        currency: 'INR',
        message: 'Complete the secure Razorpay checkout. NexTrade will provision only after server-side payment verification.',
      };
    } catch (error) {
      await this.prisma.staticIpServers.update({
        where: { id: server.id },
        data: { paymentStatus: 'CHECKOUT_FAILED', status: 'PAYMENT_FAILED' },
      });
      throw error;
    }
  }

  async handlePaymentCallback(query: {
    razorpay_payment_id?: string;
    razorpay_payment_link_id?: string;
    razorpay_payment_link_reference_id?: string;
    razorpay_payment_link_status?: string;
    razorpay_signature?: string;
  }) {
    const paymentLinkId = String(query.razorpay_payment_link_id ?? '');
    const referenceId = String(query.razorpay_payment_link_reference_id ?? '');
    const status = String(query.razorpay_payment_link_status ?? '');
    const paymentId = String(query.razorpay_payment_id ?? '');
    const signature = String(query.razorpay_signature ?? '');
    this.razorpay.verifyCallbackSignature({ paymentLinkId, referenceId, status, paymentId, signature });
    if (!paymentLinkId || !referenceId || !paymentId || status.toLowerCase() !== 'paid') {
      throw new ConflictException('Razorpay has not confirmed a paid payment link.');
    }
    return this.verifyAndProvision(paymentLinkId, referenceId);
  }

  async handlePaymentWebhook(rawBody: Buffer, signature: string) {
    this.razorpay.verifyWebhookSignature(rawBody, signature);
    let event: any;
    try { event = JSON.parse(rawBody.toString('utf8')); }
    catch { throw new BadRequestException('Invalid Razorpay webhook JSON.'); }
    const entity = event?.payload?.payment_link?.entity;
    if (event?.event !== 'payment_link.paid' || !entity?.id || !entity?.reference_id) {
      return { received: true, ignored: true, event: event?.event ?? 'unknown' };
    }
    return this.verifyAndProvision(String(entity.id), String(entity.reference_id));
  }

  private async verifyAndProvision(paymentLinkId: string, referenceId: string) {
    const server = await this.prisma.staticIpServers.findFirst({
      where: { paymentLinkId, paymentReferenceId: referenceId, provider: 'E2E_NETWORKS' },
    });
    if (!server) throw new NotFoundException('NexTrade VPS purchase reference was not found.');
    if (['PROVISIONING', 'PROVISIONED', 'IP_VERIFIED', 'ASSIGNED'].includes(server.status)) {
      return { server, idempotent: true };
    }
    const payment = await this.razorpay.fetchPaymentLink(paymentLinkId);
    if (payment?.reference_id !== referenceId || payment?.status !== 'paid' || Number(payment?.amount_paid) < Number(payment?.amount)) {
      throw new ConflictException('Razorpay payment is not fully captured. E2E provisioning was not started.');
    }

    await this.prisma.staticIpServers.update({
      where: { id: server.id },
      data: {
        paymentStatus: 'PAID',
        amountPaid: (Number(payment.amount_paid) / 100).toFixed(2),
        status: 'PROVISIONING',
        notes: 'Razorpay payment verified server-to-server. Creating E2E reserved IPv4 and VPS.',
      },
    });

    try {
      const plan = (await this.e2e.listUbuntuPlans()).find((item: any) => item.plan === server.planCode);
      if (!plan) throw new ConflictException('The purchased E2E plan is no longer available. Contact support; do not charge again.');
      const reserved = await this.e2e.reserveIpv4();
      const node = await this.e2e.createNode({
        name: `nextrade-${server.id.slice(0, 8)}`,
        plan: plan.plan,
        image: plan.image,
        imageId: Number(plan.imageId),
        reservedIp: reserved.ipAddress,
        sshPublicKey: process.env.E2E_GATEWAY_SSH_PUBLIC_KEY?.trim() || '',
      });
      const updated = await this.prisma.staticIpServers.update({
        where: { id: server.id },
        data: {
          publicIpv4: reserved.ipAddress,
          externalOrderRef: String(node.nodeId),
          providerResourceId: String(node.nodeId),
          providerProjectId: process.env.E2E_PROJECT_ID,
          providerRegion: process.env.E2E_REGION || 'Chennai',
          status: 'PROVISIONED',
          routeStatus: 'NOT_CONFIGURED',
          gatewayStatus: 'NOT_CONFIGURED',
          provisioningError: null,
          notes: 'E2E accepted the node creation request and reserved IPv4. Dedicated egress gateway configuration and source-IP verification are still required.',
        },
      });
      return { server: updated, providerNodeId: node.nodeId, publicIpv4: reserved.ipAddress, routeReady: false };
    } catch (error: any) {
      await this.prisma.staticIpServers.update({
        where: { id: server.id },
        data: {
          status: 'PROVISIONING_FAILED',
          paymentStatus: 'PAID',
          provisioningError: String(error?.message ?? 'Provider provisioning failed').slice(0, 1000),
          notes: 'Payment was verified but E2E provisioning failed. Do not charge the customer again; support must retry provisioning or refund.',
        },
      });
      throw error;
    }
  }

  async registerProvisionedServer(id: string, tenantId: string, input: { publicIpv4: string; externalOrderRef?: string; notes?: string }) {
    const server = await this.findServer(id, tenantId);
    if (server.provider === 'E2E_NETWORKS') {
      throw new ConflictException('E2E resources are populated from the verified provider API; manual IP registration is disabled.');
    }
    const publicIpv4 = String(input.publicIpv4 ?? '').trim();
    if (isIP(publicIpv4) !== 4) throw new BadRequestException('Enter a valid public IPv4 address.');
    return this.prisma.staticIpServers.update({
      where: { id },
      data: { publicIpv4, externalOrderRef: input.externalOrderRef?.trim() || null, notes: input.notes?.trim() || server.notes, status: 'PROVISIONED', ipVerifiedAt: null, routeStatus: 'NOT_CONFIGURED' },
    });
  }

  async verifyServerIp(id: string, tenantId: string, observedIpv4?: string) {
    const server = await this.findServer(id, tenantId);
    if (!server.publicIpv4) throw new ConflictException('The provider has not returned a public IPv4 yet.');

    if (server.provider === 'E2E_NETWORKS') {
      if (!server.providerResourceId) throw new ConflictException('E2E node ID is missing; provider verification cannot continue.');
      const [nodes, reservedIps] = await Promise.all([
        this.e2e.listNodes(),
        this.e2e.getReservedIps(),
      ]);
      const node = nodes.find((item: any) =>
        String(item?.id ?? item?.vm_id ?? item?.node_id ?? '') === String(server.providerResourceId),
      );
      const reserved = reservedIps.find((item: any) =>
        String(item?.ip_address ?? item?.ip ?? '') === server.publicIpv4,
      );
      const nodeStatus = String(node?.status ?? node?.state ?? '').toLowerCase();
      const ipStatus = String(reserved?.status ?? '').toLowerCase();
      const attachedNodeId = reserved?.vm_id ?? reserved?.node_id ?? reserved?.resource_id;
      const nodeIp = String(node?.public_ip ?? node?.public_ipv4 ?? node?.ip_address ?? '');
      if (!node || !['running', 'active'].includes(nodeStatus)) {
        throw new ConflictException('E2E has not confirmed that this VPS is running yet. Refresh and retry after the provider reports Running.');
      }
      if (!reserved || !['attached', 'assigned', 'in-use', 'in_use'].includes(ipStatus)) {
        throw new ConflictException('E2E has not confirmed that the reserved IPv4 is attached to the VPS.');
      }
      if (attachedNodeId != null && String(attachedNodeId) !== String(server.providerResourceId)) {
        throw new ConflictException('E2E reports that this reserved IPv4 is attached to a different resource.');
      }
      if (nodeIp && nodeIp !== server.publicIpv4) {
        throw new ConflictException('E2E node public IPv4 does not match the reserved IPv4 stored in NexTrade.');
      }
    } else {
      const observed = String(observedIpv4 ?? '').trim();
      if (isIP(observed) !== 4 || observed !== server.publicIpv4) {
        throw new ConflictException('The observed outgoing IPv4 does not match the registered public IPv4.');
      }
    }

    return this.prisma.staticIpServers.update({
      where: { id },
      data: { ipVerifiedAt: new Date(), status: 'IP_VERIFIED' },
    });
  }

  async assignServer(id: string, tenantId: string, brokerAccountId: string) {
    const server = await this.findServer(id, tenantId);
    const isExternalProvider = server.provider !== 'E2E_NETWORKS';
    if (isExternalProvider) {
      // External IPs can be linked to an account before routing is configured.
      // Broker login and live API access remain blocked by BrokerAccountsService until
      // gatewayStatus and routeStatus are both READY.
      if (!server.publicIpv4 || !['PROVISIONED', 'IP_VERIFIED'].includes(server.status)) {
        throw new ConflictException('Register a valid external public IPv4 before assigning it.');
      }
    } else {
      if (!server.publicIpv4 || !server.ipVerifiedAt || server.status !== 'IP_VERIFIED') {
        throw new ConflictException('Verify the server public IPv4 before assigning it.');
      }
      if (server.routeStatus !== 'READY' || server.gatewayStatus !== 'READY') {
        throw new ConflictException('The dedicated egress gateway is not installed and verified yet. Assignment is blocked to prevent broker traffic using the wrong IP.');
      }
    }
    if (server.assignedBrokerAccountId) throw new ConflictException('This server is already assigned.');
    const account = await this.prisma.brokerAccounts.findFirst({
      where: { id: brokerAccountId, tenantId, deletedAt: null },
      include: { staticIpServer: true },
    });
    if (!account) throw new NotFoundException('Broker account not found in this tenant.');
    if (account.staticIpServer) throw new ConflictException('This broker account already has a dedicated server assigned.');
    if (account.staticIp && account.staticIp !== server.publicIpv4) {
      throw new ConflictException('This broker account already has a different static IP saved.');
    }
    return this.prisma.$transaction(async (tx) => {
      const assigned = await tx.staticIpServers.update({
        where: { id },
        data: { assignedBrokerAccountId: brokerAccountId, status: 'ASSIGNED' },
      });
      await tx.brokerAccounts.update({ where: { id: brokerAccountId }, data: { staticIp: server.publicIpv4 } });
      return assigned;
    });
  }

  async unassignServer(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (!server.assignedBrokerAccountId) throw new ConflictException('This server is not assigned.');
    return this.prisma.$transaction(async (tx) => {
      await tx.brokerAccounts.updateMany({ where: { id: server.assignedBrokerAccountId!, tenantId }, data: { staticIp: null } });
      return tx.staticIpServers.update({
        where: { id },
        data: { assignedBrokerAccountId: null, status: 'IP_VERIFIED' },
      });
    });
  }

  async cancelRequest(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (server.paymentStatus === 'PAID' || server.providerResourceId || server.publicIpv4) {
      throw new ConflictException('Paid or provisioned resources cannot be cancelled here. Use the provider release and payment refund workflow.');
    }
    if (server.assignedBrokerAccountId) throw new ConflictException('Unassign the server before cancelling it.');
    return this.prisma.staticIpServers.update({ where: { id }, data: { status: 'CANCELLED' } });
  }

  private async findServer(id: string, tenantId: string) {
    const server = await this.prisma.staticIpServers.findFirst({ where: { id, tenantId } });
    if (!server) throw new NotFoundException('Static IP server record not found.');
    return server;
  }
}
