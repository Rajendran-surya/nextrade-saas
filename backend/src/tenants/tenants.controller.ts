import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards } from '@nestjs/common';
import { TenantsService } from './tenants.service';
import { JwtAuthGuard } from '../auth/guards/auth.guard';
import { PermissionsGuard } from '../guards/permissions.guard';
import { Permissions } from '../guards/permissions.guard';
import { CurrentUser } from '../decorators/current-user.decorator';

@Controller('tenants')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class TenantsController {
  constructor(private service: TenantsService) {}

  @Get()
  @Permissions('tenants:read')
  list(@CurrentUser() user: any) {
    return this.service.findAll();
  }

  @Get(':id')
  @Permissions('tenants:read')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('tenants:create')
  create(@Body() body: any) {
    return this.service.create(body);
  }

  @Patch(':id')
  @Permissions('tenants:update')
  update(@Param('id') id: string, @Body() body: any) {
    return this.service.update(id, body);
  }

  @Delete(':id')
  @Permissions('tenants:delete')
  remove(@Param('id') id: string) {
    return this.service.remove(id);
  }
}