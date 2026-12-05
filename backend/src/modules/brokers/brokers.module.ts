import { Module } from '@nestjs/common';
import { PrismaService } from '../../database/prisma.service';
import { BrokerAdapterFactory } from './adapters/broker-adapter.factory';
import { AliceBlueAdapter } from './adapters/aliceblue/alice-blue.adapter';
import { AngelOneAdapter } from './adapters/angelone/angel-one.adapter';

@Module({
  providers: [
    BrokerAdapterFactory,
    AliceBlueAdapter,
    AngelOneAdapter,
    PrismaService,
  ],
  exports: [BrokerAdapterFactory, AliceBlueAdapter, AngelOneAdapter],
})
export class BrokersModule {}