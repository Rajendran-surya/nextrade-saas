import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, ForbiddenException } from '@nestjs/common';
import { TenantsService } from './tenants.service';
import { JwtAuthGuard } from '../auth/guards/auth.guard';
import { PermissionsGuard } from '../guards/permissions.guard';
import { Permissions } from '../guards/permissions.guard';
import { CurrentUser } from '../decorators/current-user.decorator';

@Controller('tenants')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class TenantsController {
  constructor(private service: TenantsService) {}

  private isPlatformAdmin(user: any): boolean {
    return user?.role === 'super_admin' || user?.roles?.includes('super_admin');
  }

  @Get()
  @Permissions('tenants:read')
  list(@CurrentUser() user: any) {
    return this.isPlatformAdmin(user)
      ? this.service.findAll()
      : this.service.findOne(user.tenantId).then((tenant) => tenant ? [tenant] : []);
  }

  @Get(':id')
  @Permissions('tenants:read')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    if (!this.isPlatformAdmin(user) && id !== user.tenantId) {
      throw new ForbiddenException('You can only access your own tenant');
    }
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('tenants:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    if (!this.isPlatformAdmin(user)) throw new ForbiddenException('Only platform administrators can create tenants');
    return this.service.create(body);
  }

  @Patch(':id')
  @Permissions('tenants:update')
  update(@Param('id') id: string, @Body() body: any, @CurrentUser() user: any) {
    if (!this.isPlatformAdmin(user) && id !== user.tenantId) {
      throw new ForbiddenException('You can only update your own tenant');
    }
    return this.service.update(id, this.isPlatformAdmin(user) ? body : { name: body.name });
  }

  @Delete(':id')
  @Permissions('tenants:delete')
  remove(@Param('id') id: string, @CurrentUser() user: any) {
    if (!this.isPlatformAdmin(user)) throw new ForbiddenException('Only platform administrators can deactivate tenants');
    return this.service.remove(id);
  }
}
