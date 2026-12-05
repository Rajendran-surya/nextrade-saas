import { Controller, Get, Post, Body, Param, Patch, Delete, UseGuards, Query } from '@nestjs/common';
import { PagesService } from './pages.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('pages')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class PagesController {
  constructor(private service: PagesService) {}

  @Get()
  @Permissions('pages:read')
  list(@CurrentUser() user: any, @Query('tenantId') tenantId?: string) {
    return this.service.findAll(tenantId || user.tenantId);
  }

  @Get(':id')
  @Permissions('pages:read')
  get(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Post()
  @Permissions('pages:create')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.create(body, user.tenantId);
  }

  @Patch(':id')
  @Permissions('pages:update')
  update(@Param('id') id: string, @Body() body: any) {
    return this.service.update(id, body);
  }

  @Delete(':id')
  @Permissions('pages:delete')
  remove(@Param('id') id: string) {
    return this.service.remove(id);
  }
}