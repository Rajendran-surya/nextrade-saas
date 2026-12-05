import { Controller, Get, Post, Body, Param, Patch, UseGuards, Query } from '@nestjs/common';
import { NotificationsService } from './notifications.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('notifications')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class NotificationsController {
  constructor(private service: NotificationsService) {}

  @Get()
  @Permissions('notifications:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(tenantId || user.tenantId);
  }

  @Get('preferences')
  @Permissions('notifications:read')
  preferences(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(tenantId || user.tenantId, user.userId);
  }

  @Post('preferences')
  @Permissions('notifications:update')
  upsert(@Body() body: any, @CurrentUser() user: any) {
    return this.service.upsert(body, user.tenantId, user.userId);
  }
}