import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID, createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { isIP } from 'node:net';
import { PrismaService } from '../../database/prisma.service';
import { E2ENetworksClient } from './e2e-networks.client';
import { RazorpayPaymentClient } from './razorpay-payment.client';

const encryptionSecret = process.env.ENCRYPTION_KEY ?? 'nextrade-local-development-key-change-before-production';
const proxyEncryptionKey = /^[0-9a-fA-F]{64}$/.test(encryptionSecret)
  ? Buffer.from(encryptionSecret, 'hex')
  : createHash('sha256').update(encryptionSecret).digest();
function encryptProxyValue(value: string): string {
  const iv = randomBytes(16);
  const cipher = createCipheriv('aes-256-cbc', proxyEncryptionKey, iv);
  return iv.toString('hex') + ':' + cipher.update(value, 'utf8', 'hex') + cipher.final('hex');
}
function decryptProxyValue(value: string): string {
  const [iv, encrypted] = value.split(':');
  const decipher = createDecipheriv('aes-256-cbc', proxyEncryptionKey, Buffer.from(iv, 'hex'));
  return decipher.update(encrypted, 'hex', 'utf8') + decipher.final('utf8');
}
function omitProxyCredentials<T extends {
  proxyHostEncrypted: string | null;
  proxyUsernameEncrypted: string | null;
  proxyPasswordEncrypted: string | null;
}>(server: T) {
  const {
    proxyHostEncrypted: _proxyHostEncrypted,
    proxyUsernameEncrypted: _proxyUsernameEncrypted,
    proxyPasswordEncrypted: _proxyPasswordEncrypted,
    ...safeServer
  } = server;
  return safeServer;
}

function normalizeIpv6Address(value: string): string {
  const input = value.trim().toLowerCase();
  if (isIP(input) !== 6) throw new BadRequestException('Invalid IPv6 address.');
  const halves = input.split('::');
  if (halves.length > 2) throw new BadRequestException('Invalid IPv6 address.');
  const parseSide = (side: string) => side ? side.split(':').flatMap((part) => {
    if (part.includes('.')) {
      const octets = part.split('.').map(Number);
      if (octets.length !== 4 || octets.some((octet) => !Number.isInteger(octet) || octet < 0 || octet > 255)) {
        throw new BadRequestException('Invalid IPv6 address.');
      }
      return [((octets[0] << 8) | octets[1]).toString(16), ((octets[2] << 8) | octets[3]).toString(16)];
    }
    return [part];
  }) : [];
  const left = parseSide(halves[0]);
  const right = halves.length === 2 ? parseSide(halves[1]) : [];
  const missing = 8 - left.length - right.length;
  if ((halves.length === 1 && missing !== 0) || (halves.length === 2 && missing < 1)) {
    throw new BadRequestException('Invalid IPv6 address.');
  }
  return [...left, ...Array(missing).fill('0'), ...right].map((part) => part.padStart(4, '0')).join(':');
}

function createProxyUrl(protocol: string, host: string, port: number, username: string, password: string) {
  const proxyHost = isIP(host) === 6 ? `[${host}]` : host;
  return `${protocol}://${encodeURIComponent(username)}:${encodeURIComponent(password)}@${proxyHost}:${port}`;
}

function normalizeProxyHost(value: string) {
  const host = value.startsWith('[') && value.endsWith(']') ? value.slice(1, -1) : value;
  if (!host || /[\s/?#@\\]/.test(host) || (host.includes(':') && isIP(host) !== 6)) {
    throw new BadRequestException('Enter a valid TrueIP proxy host.');
  }
  const urlHost = isIP(host) === 6 ? `[${host}]` : host;
  try {
    const parsed = new URL(`http://${urlHost}:1`);
    if (parsed.username || parsed.password || parsed.pathname !== '/' || parsed.port !== '1') {
      throw new Error('Invalid proxy host');
    }
  } catch {
    throw new BadRequestException('Enter a valid TrueIP proxy host.');
  }
  return host;
}

@Injectable()
export class StaticIpService {
  private readonly logger = new Logger(StaticIpService.name);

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
    const servers = await this.prisma.staticIpServers.findMany({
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
    return servers.map(omitProxyCredentials);
  }

  async registerExternalIp(tenantId: string, input: {
    provider: string; publicIp?: string; publicIpv4?: string; publicIpv6?: string; ipFamily?: string;
    serviceReference?: string; notes?: string; proxyProtocol?: string; proxyHost?: string;
    proxyPort?: number; proxyUsername?: string; proxyPassword?: string;
  }) {
    const provider = String(input?.provider ?? '').trim().slice(0, 80);
    const publicIpv4 = String(input?.publicIpv4 ?? (input?.ipFamily === 'IPV4' ? input?.publicIp : '') ?? '').trim();
    const publicIpv6 = String(input?.publicIpv6 ?? (input?.ipFamily === 'IPV6' ? input?.publicIp : '') ?? '').trim();
    const ipFamily = String(input?.ipFamily ?? (publicIpv4 && publicIpv6 ? 'BOTH' : publicIpv6 ? 'IPV6' : 'IPV4')).toUpperCase();
    if (!provider) throw new BadRequestException('Enter the static IP provider name.');
    if (!['IPV4', 'IPV6', 'BOTH'].includes(ipFamily)) throw new BadRequestException('Select IPv4, IPv6 or Both.');
    if ((ipFamily === 'IPV4' || ipFamily === 'BOTH') && isIP(publicIpv4) !== 4) {
      throw new BadRequestException('Enter a valid public IPv4 address.');
    }
    if ((ipFamily === 'IPV6' || ipFamily === 'BOTH') && isIP(publicIpv6) !== 6) {
      throw new BadRequestException('Enter a valid public IPv6 address.');
    }
    if (ipFamily === 'IPV4' && publicIpv6 || ipFamily === 'IPV6' && publicIpv4) {
      throw new BadRequestException('The entered IP addresses do not match the selected IP version.');
    }
    if (publicIpv4) {
      const octets = publicIpv4.split('.').map(Number);
      if (octets[0] === 10 || octets[0] === 127 || octets[0] === 0 || (octets[0] === 169 && octets[1] === 254) ||
          (octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31) || (octets[0] === 192 && octets[1] === 168) || octets[0] >= 224) {
        throw new BadRequestException('Enter a public IPv4 address, not a private or reserved address.');
      }
    }
    if (publicIpv6 && (['::', '::1'].includes(publicIpv6.toLowerCase()) || /^(fc|fd|fe80:|ff)/i.test(publicIpv6))) {
      throw new BadRequestException('Enter a globally routable public IPv6 address.');
    }
    const proxyProtocol = String(input?.proxyProtocol ?? 'http').toLowerCase();
    const rawProxyHost = String(input?.proxyHost ?? '').trim();
    const proxyHost = ipFamily === 'IPV4' ? rawProxyHost : normalizeProxyHost(rawProxyHost);
    const proxyPort = Number(input?.proxyPort ?? 0);
    const proxyUsername = String(input?.proxyUsername ?? '').trim();
    const proxyPassword = String(input?.proxyPassword ?? '');
    if (ipFamily !== 'IPV4' && (!['http', 'https'].includes(proxyProtocol) || !Number.isInteger(proxyPort) || proxyPort < 1 || proxyPort > 65535 || !proxyUsername || !proxyPassword)) {
      throw new BadRequestException('Enter the TrueIP proxy host, port, username and password for IPv6 routing.');
    }
    try {
      return await this.prisma.staticIpServers.create({
        data: {
          tenantId, provider, planCode: 'EXTERNAL', planName: `Externally purchased static ${ipFamily}`,
          monthlyPrice: '0.00', currency: 'INR', status: 'PROVISIONED',
          publicIpv4: publicIpv4 || null, publicIpv6: publicIpv6 || null,
          ipFamily, proxyProtocol: ipFamily === 'IPV4' ? null : proxyProtocol,
          proxyPort: ipFamily === 'IPV4' ? null : proxyPort,
          proxyHostEncrypted: ipFamily === 'IPV4' ? null : encryptProxyValue(proxyHost),
          proxyUsernameEncrypted: ipFamily === 'IPV4' ? null : encryptProxyValue(proxyUsername),
          proxyPasswordEncrypted: ipFamily === 'IPV4' ? null : encryptProxyValue(proxyPassword),
          externalOrderRef: String(input.serviceReference ?? '').trim().slice(0, 120) || null,
          paymentStatus: 'NOT_APPLICABLE', gatewayStatus: 'NOT_CONFIGURED', routeStatus: 'NOT_CONFIGURED',
          notes: String(input.notes ?? '').trim().slice(0, 1000) || 'External static IP registered. Verify the actual egress route before broker use.',
        },
        select: { id: true, provider: true, planName: true, status: true, publicIpv4: true, publicIpv6: true, ipFamily: true, proxyPort: true, proxyProtocol: true, externalOrderRef: true, gatewayStatus: true, routeStatus: true, createdAt: true },
      });
    } catch (error: any) {
      if (error?.code === 'P2002') throw new ConflictException('This public IP address is already registered.');
      throw error;
    }
  }

  async verifyExternalIp(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (server.provider === 'E2E_NETWORKS') {
      throw new ConflictException('Use E2E provider verification for E2E resources.');
    }
    if (server.ipFamily === 'IPV4') {
      throw new ConflictException('Direct IPv4 verification requires the NexTrade backend itself to egress through this purchased IPv4. Configure a supported gateway/proxy first.');
    }
    const hasProxyDetails = [
      server.proxyHostEncrypted,
      server.proxyUsernameEncrypted,
      server.proxyPasswordEncrypted,
      server.proxyPort,
    ].every(Boolean);
    if (!hasProxyDetails) {
      throw new ConflictException('TrueIP proxy details are incomplete. Save the proxy host, port, username and password first.');
    }
    if (!server.publicIpv6) {
      throw new ConflictException('Registered public IPv6 address is missing.');
    }

    const proxyUrl = createProxyUrl(
      server.proxyProtocol ?? 'http',
      decryptProxyValue(server.proxyHostEncrypted!),
      server.proxyPort!,
      decryptProxyValue(server.proxyUsernameEncrypted!),
      decryptProxyValue(server.proxyPasswordEncrypted!),
    );
    const endpoint = 'https://apiconnect-v2.angelone.in';
    const started = Date.now();
    const probeTimeoutMs = 12_000;
    const verificationDeadlineMs = 30_000;
    const deadline = started + verificationDeadlineMs;
    type VerificationStage = 'exit_ip' | 'angel_one_transport';
    const verificationError = (stage: VerificationStage, code: string, message: string) =>
      Object.assign(new Error(message), { verificationStage: stage, verificationCode: code });

    const timeoutForProbe = (stage: VerificationStage) => {
      const remainingMs = deadline - Date.now();
      if (remainingMs <= 0) {
        throw verificationError(stage, 'VERIFICATION_DEADLINE_EXCEEDED', 'The verification deadline was exceeded.');
      }
      return Math.min(probeTimeoutMs, remainingMs);
    };

    const probe = async (
      url: string,
      stage: VerificationStage,
      timeoutMs: number,
    ): Promise<{ status: number; body: string }> =>
      new Promise((resolve, reject) => {
        const https = require('node:https');
        const { HttpsProxyAgent } = require('https-proxy-agent');
        const agent = new HttpsProxyAgent(proxyUrl, { timeout: timeoutMs });
        let request: any;
        let settled = false;
        let timer: NodeJS.Timeout;

        const cleanup = () => {
          clearTimeout(timer);
          agent.destroy();
        };
        const fail = (code: string, message: string) => {
          if (settled) return;
          settled = true;
          cleanup();
          request?.destroy();
          reject(verificationError(stage, code, message));
        };

        // Start before the proxy CONNECT handshake so a stalled connection is bounded.
        timer = setTimeout(() => {
          fail('PROBE_TIMEOUT', 'The TrueIP proxy probe exceeded its time limit.');
        }, timeoutMs);
        timer.unref?.();

        request = https.get(
          url,
          { agent, timeout: timeoutMs, headers: { Accept: 'application/json' } },
          (response: any) => {
            let body = '';
            let bodyBytes = 0;
            response.setEncoding('utf8');
            response.on('data', (chunk: string) => {
              if (settled) return;
              bodyBytes += Buffer.byteLength(chunk);
              if (bodyBytes > 64 * 1024) {
                fail('RESPONSE_TOO_LARGE', 'The verification endpoint returned an unexpectedly large response.');
                return;
              }
              body += chunk;
            });
            response.once('aborted', () => {
              fail('RESPONSE_ABORTED', 'The verification endpoint closed the response unexpectedly.');
            });
            response.once('error', () => {
              fail('RESPONSE_ERROR', 'The verification response could not be read.');
            });
            response.once('end', () => {
              if (settled) return;
              settled = true;
              cleanup();
              resolve({ status: response.statusCode ?? 0, body });
            });
          },
        );

        // https-proxy-agent emits this event for the CONNECT handshake itself.
        // Reject proxy-side 407/4xx responses instead of treating them as target responses.
        request.once('proxyConnect', (connect: any) => {
          if (connect?.statusCode !== 200) {
            fail(
              connect?.statusCode === 407 ? 'PROXY_AUTH_FAILED' : 'PROXY_CONNECT_REJECTED',
              'TrueIP proxy rejected the HTTPS tunnel connection.',
            );
          }
        });
        request.once('timeout', () => {
          fail('PROBE_TIMEOUT', 'The TrueIP proxy probe exceeded its time limit.');
        });
        request.once('error', () => {
          fail('PROXY_OR_TRANSPORT_ERROR', 'The TrueIP proxy connection or HTTPS request failed.');
        });
      });

    let stage: VerificationStage = 'exit_ip';
    try {
      const echo = await probe('https://ifconfig.co/json', stage, timeoutForProbe(stage));
      if (echo.status < 200 || echo.status >= 300) {
        throw verificationError(stage, 'EXIT_IP_HTTP_ERROR', 'The exit-IP service returned an unsuccessful HTTP response.');
      }

      let observedIp = '';
      try {
        observedIp = String(JSON.parse(echo.body)?.ip ?? '').trim();
      } catch {
        throw verificationError(stage, 'INVALID_EXIT_IP_RESPONSE', 'The exit-IP service returned an invalid response.');
      }
      if (isIP(observedIp) !== 6) {
        throw verificationError(stage, 'INVALID_EXIT_IPV6', 'The TrueIP proxy did not return a valid IPv6 exit address.');
      }
      if (normalizeIpv6Address(observedIp) !== normalizeIpv6Address(server.publicIpv6)) {
        throw verificationError(stage, 'IPV6_MISMATCH', 'The observed proxy exit IPv6 does not match the registered IPv6 address.');
      }

      stage = 'angel_one_transport';
      const api = await probe(endpoint + '/', stage, timeoutForProbe(stage));
      // A genuine destination HTTP response (including 401/403/404) proves transport only.
      // Proxy CONNECT failures have already been rejected by the proxyConnect event.
      if (!api.status || api.status >= 500) {
        throw verificationError(stage, 'ANGEL_ONE_TRANSPORT_FAILED', 'The Angel One v2 endpoint did not return a usable HTTP response.');
      }

      if (Date.now() > deadline) {
        throw verificationError(stage, 'VERIFICATION_DEADLINE_EXCEEDED', 'The verification deadline was exceeded.');
      }

      const verifiedAt = new Date();
      await this.prisma.staticIpServers.update({
        where: { id, tenantId },
        data: { ipVerifiedAt: verifiedAt, status: 'IP_VERIFIED', gatewayStatus: 'READY', routeStatus: 'READY' },
      });
      return {
        verified: true,
        status: 'READY',
        verificationSource: 'NEXTRADE_BACKEND_THROUGH_TRUEIP_PROXY',
        ipFamily: server.ipFamily,
        expectedIp: server.publicIpv6,
        observedIp,
        endpoint,
        endpointHttpStatus: api.status,
        durationMs: Date.now() - started,
        verifiedAt,
        message: 'The NexTrade backend reached the internet through the configured TrueIP proxy, and its observed IPv6 matched the registered address. Angel One v2 transport is reachable; broker authentication is not tested.',
      };
    } catch (error: any) {
      const failureStage: VerificationStage =
        error?.verificationStage === 'angel_one_transport' ? 'angel_one_transport' : stage;
      const allowedCodes = new Set([
        'VERIFICATION_DEADLINE_EXCEEDED',
        'PROBE_TIMEOUT',
        'PROXY_AUTH_FAILED',
        'PROXY_CONNECT_REJECTED',
        'PROXY_OR_TRANSPORT_ERROR',
        'RESPONSE_TOO_LARGE',
        'RESPONSE_ABORTED',
        'RESPONSE_ERROR',
        'EXIT_IP_HTTP_ERROR',
        'INVALID_EXIT_IP_RESPONSE',
        'INVALID_EXIT_IPV6',
        'IPV6_MISMATCH',
        'ANGEL_ONE_TRANSPORT_FAILED',
      ]);
      const failureCode = allowedCodes.has(error?.verificationCode)
        ? error.verificationCode
        : 'VERIFICATION_FAILED';

      // A cleanup failure must not replace the original verification failure.
      try {
        await this.prisma.staticIpServers.update({
          where: { id, tenantId },
          data: {
            ipVerifiedAt: null,
            gatewayStatus: 'NOT_CONFIGURED',
            routeStatus: 'NOT_CONFIGURED',
            status: 'PROVISIONED',
          },
        });
      } catch {
        this.logger.error('Could not reset the TrueIP verification state after a failed verification.');
      }

      throw new ServiceUnavailableException({
        verified: false,
        status: 'FAILED',
        message: 'TrueIP verification failed from the NexTrade backend.',
        stage: failureStage,
        errorCode: failureCode,
        endpoint,
      });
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
        server: omitProxyCredentials(updated),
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
      return { server: omitProxyCredentials(server), idempotent: true };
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
      return { server: omitProxyCredentials(updated), providerNodeId: node.nodeId, publicIpv4: reserved.ipAddress, routeReady: false };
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
    }).then(omitProxyCredentials);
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
    }).then(omitProxyCredentials);
  }

  async assignServer(id: string, tenantId: string, brokerAccountId: string) {
    const server = await this.findServer(id, tenantId);
    const isExternalProvider = server.provider !== 'E2E_NETWORKS';
    if (isExternalProvider) {
      const publicIp = server.ipFamily === 'IPV4' ? server.publicIpv4 : server.publicIpv6;
      if(!publicIp||!['PROVISIONED','IP_VERIFIED','ASSIGNED'].includes(server.status)) throw new ConflictException('Register a valid external public IP before assigning it.');
      const target=await this.prisma.brokerAccounts.findFirst({where:{id:brokerAccountId,tenantId,deletedAt:null},include:{broker:true}});
      if(!target) throw new NotFoundException('Broker account not found in this tenant.');
      if((server.ipFamily === 'IPV6' || server.ipFamily === 'BOTH')&&target.broker.code!=='ANGELONE') throw new ConflictException('IPv6 assignment is currently supported only for Angel One.');
      if((server.ipFamily === 'IPV6' || server.ipFamily === 'BOTH')&&(!server.ipVerifiedAt||server.gatewayStatus!=='READY'||server.routeStatus!=='READY')) throw new ConflictException('Verify the TrueIP proxy exit and Angel One v2 endpoint before assigning this IPv6.');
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
    const assignedIp = server.ipFamily === 'IPV4' ? server.publicIpv4 : server.publicIpv6;
    if (account.staticIp && account.staticIp !== assignedIp) {
      throw new ConflictException('This broker account already has a different static IP saved.');
    }
    return this.prisma.$transaction(async (tx) => {
      const assigned = await tx.staticIpServers.update({
        where: { id },
        data: { assignedBrokerAccountId: brokerAccountId, status: 'ASSIGNED' },
      });
      await tx.brokerAccounts.update({ where: { id: brokerAccountId }, data: { staticIp: assignedIp } });
      return omitProxyCredentials(assigned);
    });
  }

  async unassignServer(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (!server.assignedBrokerAccountId) throw new ConflictException('This server is not assigned.');
    return this.prisma.$transaction(async (tx) => {
      await tx.brokerAccounts.updateMany({ where: { id: server.assignedBrokerAccountId!, tenantId }, data: { staticIp: null } });
      return tx.staticIpServers.update({
        where: { id },
        data: { assignedBrokerAccountId: null, status: server.ipVerifiedAt ? 'IP_VERIFIED' : 'PROVISIONED' },
      }).then(omitProxyCredentials);
    });
  }

  async deleteExternalIp(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (server.provider === 'E2E_NETWORKS') throw new ConflictException('Provider-managed E2E resources cannot be deleted here. Use the provider release and payment refund workflow.');
    if (server.assignedBrokerAccountId) throw new ConflictException('This external IP is assigned to a broker account. Unassign the account before deleting the IP.');
    return this.prisma.staticIpServers.delete({ where: { id } }).then(omitProxyCredentials);
  }

  async cancelRequest(id: string, tenantId: string) {
    const server = await this.findServer(id, tenantId);
    if (server.paymentStatus === 'PAID' || server.providerResourceId || server.publicIpv4 || server.publicIpv6) {
      throw new ConflictException('Paid or provisioned resources cannot be cancelled here. Use the provider release and payment refund workflow.');
    }
    if (server.assignedBrokerAccountId) throw new ConflictException('Unassign the server before cancelling it.');
    return this.prisma.staticIpServers.update({ where: { id }, data: { status: 'CANCELLED' } }).then(omitProxyCredentials);
  }

  private async findServer(id: string, tenantId: string) {
    const server = await this.prisma.staticIpServers.findFirst({ where: { id, tenantId } });
    if (!server) throw new NotFoundException('Static IP server record not found.');
    return server;
  }
}
