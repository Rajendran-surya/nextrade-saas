import { Controller, Get, Post, Body, Param, Delete, UseGuards, Query } from '@nestjs/common';
import { FavoritesService } from './favorites.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('favorites')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class FavoritesController {
  constructor(private service: FavoritesService) {}

  @Get()
  @Permissions('favorites:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(user.userId, tenantId || user.tenantId);
  }

  @Post(':id')
  @Permissions('favorites:update')
  upsert(@Param() param: { id: string }, @Body() body: any, @CurrentUser() user: any) {
    return this.service.upsert({ ...body, type: param.id }, user.userId, user.tenantId);
  }

  @Delete(':id')
  @Permissions('favorites:update')
  remove(@Param() param: { id: string }, @CurrentUser() user: any) {
    return this.service.remove(user.userId, param.id, '');
  }
}