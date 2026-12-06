import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { StaticIpController } from './static-ip.controller';
import { StaticIpService } from './static-ip.service';
import { StaticIpWebhookController } from './static-ip-webhook.controller';
import { E2ENetworksClient } from './e2e-networks.client';
import { RazorpayPaymentClient } from './razorpay-payment.client';

@Module({
  providers: [StaticIpService, PrismaService, E2ENetworksClient, RazorpayPaymentClient],
  controllers: [StaticIpController, StaticIpWebhookController],
  exports: [StaticIpService],
})
export class StaticIpModule {}
