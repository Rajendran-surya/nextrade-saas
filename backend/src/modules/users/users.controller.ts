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
    return this.service.findAll(tenantId || user.tenantId);
  }

  @Get(':id')
  @Permissions('users:read')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('users:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('users:update')
  update(@Param('id') id: string, @Body() body: any) {
    return this.service.update(id, body);
  }

  @Delete(':id')
  @Permissions('users:delete')
  remove(@Param('id') id: string) {
    return this.service.remove(id);
  }

  @Post(':id/roles')
  @Permissions('users:update')
  assignRole(@Param('id') id: string, @Body() body: { roleId: string }, @CurrentUser() user: any) {
    return this.service.assignRole(id, body.roleId, user.tenantId);
  }

  @Delete(':id/roles/:roleId')
  @Permissions('users:update')
  removeRole(@Param('id') id: string, @Param('roleId') roleId: string) {
    return this.service.removeRole(id, roleId);
  }

  @Get(':id/sessions')
  @Permissions('users:read')
  sessions(@Param('id') id: string) {
    return this.service.getSessions(id);
  }

  @Delete('sessions/:sessionId')
  @Permissions('users:update')
  revokeSession(@Param('sessionId') sessionId: string) {
    return this.service.revokeSession(sessionId);
  }
}