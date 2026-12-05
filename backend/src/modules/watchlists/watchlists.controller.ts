import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { WatchlistsService } from './watchlists.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('watchlists')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class WatchlistsController {
  constructor(private service: WatchlistsService) {}

  @Get()
  @Permissions('watchlists:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string, @Query('userId') userId?: string) {
    return this.service.findAll(tenantId || user.tenantId, userId);
  }

  @Get(':id')
  @Permissions('watchlists:read')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('watchlists:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId, user.userId);
  }

  @Patch(':id')
  @Permissions('watchlists:update')
  update(@Param('id') id: string, @Body() body: any) {
    return this.service.update(id, body);
  }

  @Delete(':id')
  @Permissions('watchlists:delete')
  remove(@Param('id') id: string) {
    return this.service.remove(id);
  }

  @Post(':id/symbols')
  @Permissions('watchlists:update')
  addSymbol(@Param('id') id: string, @Body() body: { instrumentId: string }, @CurrentUser() user: any) {
    return this.service.addSymbol(id, body.instrumentId, user.tenantId);
  }

  @Delete('symbols/:watchlistSymbolId')
  @Permissions('watchlists:update')
  removeSymbol(@Param('watchlistSymbolId') watchlistSymbolId: string, @CurrentUser() user: any) {
    return this.service.removeSymbol(watchlistSymbolId, user.tenantId);
  }
}