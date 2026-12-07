import { Controller, Get, Query, UseGuards, Post } from '@nestjs/common';
import { MarketDataService } from './market-data.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard, Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('market-data')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class MarketDataController {
  constructor(private service: MarketDataService) {}

  @Get('quote')
  quote(@Query('symbol') symbol: string, @Query('exchange') exchange: string, @CurrentUser() user: any) {
    return this.service.getQuote(symbol, exchange || 'NSE', user.tenantId);
  }

  @Get('depth')
  depth(@Query('symbol') symbol: string, @Query('exchange') exchange: string, @CurrentUser() user: any) {
    return this.service.getMarketDepth(symbol, exchange || 'NSE', user.tenantId);
  }

  @Get('candles')
  candles(@Query('symbol') symbol: string, @Query('exchange') exchange: string, @Query('interval') interval: string, @CurrentUser() user: any) {
    return this.service.getCandles(symbol, exchange || 'NSE', interval || 'FIVE_MINUTE', user.tenantId);
  }

  @Get('quotes')
  quotes(@Query('symbols') symbols: string, @Query('exchange') exchange: string, @CurrentUser() user: any) {
    return this.service.getQuotes((symbols || '').split(',').filter(Boolean), exchange || 'NSE', user.tenantId);
  }

  @Get('instruments/search')
  search(@Query('q') q: string, @Query('exchange') exchange?: string) {
    return this.service.searchInstruments(q || '', exchange);
  }

  @Get('instruments/status')
  @Permissions('instruments:read')
  importStatus() { return this.service.getImportStatus(); }

  @Post('instruments/import')
  @Permissions('instruments:manage')
  importMaster() { return this.service.importScripMaster(); }
}
