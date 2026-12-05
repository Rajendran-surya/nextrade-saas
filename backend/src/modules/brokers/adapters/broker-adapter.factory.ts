import { Injectable, NotFoundException } from '@nestjs/common';
import { AliceBlueAdapter } from './aliceblue/alice-blue.adapter';
import { AngelOneAdapter } from './angelone/angel-one.adapter';
import { BrokerAdapter } from './broker-adapter.interface';

@Injectable()
export class BrokerAdapterFactory {
  private adapters: Map<string, BrokerAdapter> = new Map();

  constructor() {
    this.adapters.set('ALICEBLUE', new AliceBlueAdapter());
    this.adapters.set('ANGELONE', new AngelOneAdapter());
  }

  getAdapter(brokerCode: string): BrokerAdapter {
    const adapter = this.adapters.get(brokerCode.toUpperCase());
    if (!adapter) throw new NotFoundException(`No broker adapter for code: ${brokerCode}`);
    return adapter;
  }

  listAdapters(): string[] {
    return Array.from(this.adapters.keys());
  }
}