import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { UsersService } from './users.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('users')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class UsersController {
  constructor(private service: UsersService) {}

  @Get()
  @Permissions('users:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId);
  }

  @Get(':id')
  @Permissions('users:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('users:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('users:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('users:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }

  @Post(':id/roles')
  @Permissions('users:update')
  assignRole(@Param('id') id: string, @Body() body: { roleId: string }, @CurrentUser() user: any) {
    return this.service.assignRole(id, body.roleId, user.tenantId);
  }

  @Delete(':id/roles/:roleId')
  @Permissions('users:update')
  removeRole(@Param('id') id: string, @Param('roleId') roleId: string, @CurrentUser() user: any) {
    return this.service.removeRole(id, roleId, user.tenantId);
  }

  @Get(':id/sessions')
  @Permissions('users:read')
  sessions(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.getSessions(id, user.tenantId);
  }

  @Delete('sessions/:sessionId')
  @Permissions('users:update')
  revokeSession(@Param('sessionId') sessionId: string, @CurrentUser() user: any) {
    return this.service.revokeSession(sessionId, user.tenantId);
  }
}
