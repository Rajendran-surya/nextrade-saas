import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { TradingGroupsService } from './trading-groups.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('groups')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class TradingGroupsController {
  constructor(private service: TradingGroupsService) {}

  @Get()
  @Permissions('groups:read')
  list(@CurrentUser() user: any) {
    return this.service.findAll(user.tenantId);
  }

  @Get(':id')
  @Permissions('groups:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('groups:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId, user.userId);
  }

  @Patch(':id')
  @Permissions('groups:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('groups:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }

  @Post(':id/children')
  @Permissions('groups:update')
  addChild(@Param('id') id: string, @Body() body: { brokerAccountId: string; config?: any }, @CurrentUser() user: any) {
    return this.service.addChildAccount(id, body.brokerAccountId, user.tenantId, user.userId, body.config);
  }

  @Delete('children/:groupAccountId')
  @Permissions('groups:update')
  removeChild(@Param('groupAccountId') groupAccountId: string, @CurrentUser() user: any) {
    return this.service.removeChildAccount(groupAccountId, user.tenantId);
  }
}
