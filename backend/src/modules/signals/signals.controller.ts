import { Controller, Get, Post, Body, Param, UseGuards, Query } from '@nestjs/common';
import { SignalsService } from './signals.service';
import { JwtAuthGuard } from '../../auth/guards/auth.guard';
import { PermissionsGuard } from '../../guards/permissions.guard';
import { Permissions } from '../../guards/permissions.guard';
import { CurrentUser } from '../../decorators/current-user.decorator';

@Controller('signals')
@UseGuards(JwtAuthGuard, PermissionsGuard)
export class SignalsController {
  constructor(private service: SignalsService) {}

  @Post()
  @Permissions('trades:execute')
  create(@Body() body: any, @CurrentUser() user: any) {
    return this.service.createSignal(body, user.tenantId, user.userId);
  }

  @Get()
  @Permissions('trades:execute')
  list(@CurrentUser() user: any, @Query('groupId') groupId?: string) {
    return this.service.findAll(user.tenantId, groupId);
  }

  @Get(':id')
  @Permissions('trades:execute')
  get(@Param('id') id: string, @CurrentUser() user: any) {
    return this.service.findOne(id, user.tenantId);
  }
}