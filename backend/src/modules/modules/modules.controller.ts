import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { ModulesService } from './modules.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('modules')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class ModulesController {
  constructor(private service: ModulesService) {}

  @Get()
  @Permissions('modules:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(user.role === 'super_admin' ? tenantId || user.tenantId : user.tenantId);
  }

  @Get(':id')
  @Permissions('modules:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }

  @Post()
  @Permissions('modules:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('modules:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    return this.service.update(id, body, user.tenantId);
  }

  @Delete(':id')
  @Permissions('modules:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.remove(id, user.tenantId);
  }
}