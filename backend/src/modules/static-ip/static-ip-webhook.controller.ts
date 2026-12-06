import { Controller, Get, Headers, Post, Query, Req } from '@nestjs/common';
import { StaticIpService } from './static-ip.service';

@Controller('static-ip')
export class StaticIpWebhookController {
  constructor(private readonly service: StaticIpService) {}

  @Get('payment-callback')
  paymentCallback(@Query() query: any) {
    return this.service.handlePaymentCallback(query);
  }

  @Post('razorpay-webhook')
  razorpayWebhook(@Req() request: any, @Headers('x-razorpay-signature') signature: string) {
    if (!Buffer.isBuffer(request.rawBody)) {
      throw new Error('Raw webhook body is unavailable. Ensure Nest rawBody is enabled.');
    }
    return this.service.handlePaymentWebhook(request.rawBody, signature);
  }
}
