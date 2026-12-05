import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { MenusService } from './menus.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('menus')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class MenusController {
  constructor(private service: MenusService) {}

  @Get()
  @Permissions('menus:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId);
  }

  @Get(':id')
  @Permissions('menus:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('menus:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('menus:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('menus:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }
}