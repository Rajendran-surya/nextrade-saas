import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { RolesService } from './roles.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('roles')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class RolesController {
  constructor(private service: RolesService) {}

  @Get()
  @Permissions('roles:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId);
  }

  // Keep the static route before /:id so it is never captured as an id.
  @Get('permissions')
  @Permissions('roles:read')
  permissions(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findPermissions(user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId);
  }

  @Get(':id')
  @Permissions('roles:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('roles:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('roles:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('roles:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }

  @Post(':id/permissions')
  @Permissions('roles:update')
  grant(@Param('id') id: string, @Body() body: { permissionId: string }, @CurrentUser() user: any) {
    return this.service.grantPermission(id, body.permissionId, user.tenantId);
  }

  @Delete(':id/permissions/:permissionId')
  @Permissions('roles:update')
  revoke(@Param('id') id: string, @Param('permissionId') permissionId: string, @CurrentUser() user: any) {
    return this.service.revokePermission(id, permissionId, user.tenantId);
  }
}
