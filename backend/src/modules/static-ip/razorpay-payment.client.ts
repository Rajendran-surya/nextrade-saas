import { Injectable, ServiceUnavailableException, BadGatewayException, UnauthorizedException } from '@nestjs/common';
import * as crypto from 'node:crypto';

@Injectable()
export class RazorpayPaymentClient {
  private credentials() {
    const keyId = process.env.RAZORPAY_KEY_ID?.trim();
    const keySecret = process.env.RAZORPAY_KEY_SECRET?.trim();
    if (!keyId || !keySecret) {
      throw new ServiceUnavailableException('Razorpay is not configured. Set RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET in the backend environment.');
    }
    return { keyId, keySecret };
  }

  private async request(path: string, method: string, body?: unknown) {
    const { keyId, keySecret } = this.credentials();
    let response: Response;
    try {
      response = await fetch(`https://api.razorpay.com/v1${path}`, {
        method,
        headers: {
          Authorization: `Basic ${Buffer.from(`${keyId}:${keySecret}`).toString('base64')}`,
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        signal: AbortSignal.timeout(20000),
      });
    } catch (error: any) {
      throw new BadGatewayException({ message: 'Unable to reach Razorpay', transportError: error?.message ?? 'Network error' });
    }
    const payload: any = await response.json().catch(() => ({}));
    if (!response.ok) {
      throw new BadGatewayException({
        message: payload?.error?.description || `Razorpay returned HTTP ${response.status}`,
        gateway: 'RAZORPAY',
        httpStatus: response.status,
        code: payload?.error?.code ?? null,
      });
    }
    return payload;
  }

  async createPaymentLink(input: {
    amountPaise: number;
    referenceId: string;
    description: string;
    customer: { name: string; email: string; contact: string };
    callbackUrl: string;
  }) {
    if (!Number.isSafeInteger(input.amountPaise) || input.amountPaise < 100) {
      throw new BadGatewayException('Payment amount must be at least ₹1.00.');
    }
    const payload = await this.request('/payment_links', 'POST', {
      amount: input.amountPaise,
      currency: 'INR',
      accept_partial: false,
      description: input.description.slice(0, 255),
      reference_id: input.referenceId,
      customer: input.customer,
      notify: { sms: false, email: false },
      reminder_enable: false,
      callback_url: input.callbackUrl,
      callback_method: 'get',
    });
    if (!payload?.id || !payload?.short_url) {
      throw new BadGatewayException({ message: 'Razorpay did not return a valid payment link', gatewayResponse: payload });
    }
    return {
      paymentLinkId: String(payload.id),
      shortUrl: String(payload.short_url),
      status: String(payload.status ?? 'created'),
      amount: Number(payload.amount ?? input.amountPaise),
      raw: payload,
    };
  }

  async fetchPaymentLink(paymentLinkId: string) {
    return this.request(`/payment_links/${encodeURIComponent(paymentLinkId)}`, 'GET');
  }

  verifyCallbackSignature(input: {
    paymentLinkId: string;
    referenceId: string;
    status: string;
    paymentId: string;
    signature: string;
  }) {
    const { keySecret } = this.credentials();
    const message = [
      input.paymentLinkId,
      input.referenceId,
      input.status,
      input.paymentId,
    ].join('|');
    const expected = crypto.createHmac('sha256', keySecret).update(message).digest('hex');
    const supplied = Buffer.from(input.signature || '', 'hex');
    const actual = Buffer.from(expected, 'hex');
    if (supplied.length !== actual.length || !crypto.timingSafeEqual(supplied, actual)) {
      throw new UnauthorizedException('Razorpay payment callback signature is invalid.');
    }
    return true;
  }

  verifyWebhookSignature(rawBody: Buffer, signature: string) {
    const secret = process.env.RAZORPAY_WEBHOOK_SECRET?.trim();
    if (!secret) throw new ServiceUnavailableException('RAZORPAY_WEBHOOK_SECRET is not configured.');
    const expected = crypto.createHmac('sha256', secret).update(rawBody).digest('hex');
    const supplied = Buffer.from(signature || '', 'hex');
    const actual = Buffer.from(expected, 'hex');
    if (supplied.length !== actual.length || !crypto.timingSafeEqual(supplied, actual)) {
      throw new UnauthorizedException('Razorpay webhook signature is invalid.');
    }
    return true;
  }
}
