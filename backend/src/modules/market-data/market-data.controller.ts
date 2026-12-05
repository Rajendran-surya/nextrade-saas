import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { MarketDataService } from './market-data.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';

@Controller('market-data')
@UseGuards(JwtAuthGuard)
export class MarketDataController {
  constructor(private service: MarketDataService) {}

  @Get('quote')
  async quote(@Query('symbol') symbol: string, @Query('exchange') exchange: string) {
    return this.service.getQuote(symbol, exchange);
  }

  @Get('quotes')
  async quotes(@Query('symbols') symbols: string) {
    const list = symbols.split(',');
    return this.service.getQuotes(list);
  }

  @Get('instruments/search')
  async search(@Query('q') q: string, @Query('exchange') exchange?: string) {
    return this.service.searchInstruments(q, exchange);
  }
}