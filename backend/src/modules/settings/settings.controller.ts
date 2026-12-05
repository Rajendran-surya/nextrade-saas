import { Controller, Get, Post, Body, Param, Delete, UseGuards, Query } from '@nestjs/common';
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
    const scopedTenantId = user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId;
    return this.service.findAll(scopedTenantId);
  }

  @Get(':id')
  @Permissions('settings:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('settings:update')
  upsert(@Body() body: { key: string; value: any }, @CurrentUser() user: any) {
    return this.service.upsert(user.tenantId, body.key, body.value);
  }

  @Delete(':id')
  @Permissions('settings:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }
}
