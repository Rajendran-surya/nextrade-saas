import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { SettingsService } from './settings.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('settings')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class SettingsController {
  constructor(private service: SettingsService) {}

  @Get()
  @Permissions('settings:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(tenantId || user.tenantId);
  }

  @Get(':id')
  @Permissions('settings:read')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('settings:update')
  upsert(@Body() body: { key: string; value: any; tenantId?: string }, @CurrentUser() user: any) {
    return this.service.upsert(body.tenantId ?? user.tenantId, body.key, body.value);
  }

  @Delete(':id')
  @Permissions('settings:delete')
  remove(@Param('id') id: string) {
    return this.service.remove(id);
  }
}